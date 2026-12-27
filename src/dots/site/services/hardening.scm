(define-module (dots site services hardening)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu services sysctl)
  #:use-module (gnu packages linux)
  #:use-module (guix gexp)
  #:export (open
            %hardened-sysctl
            %hardened-kernel-arguments
            %blacklisted-modules
            merge-module-blacklist
            hardening-services firewall-service-type))

(define %hardened-sysctl
  '(("kernel.kptr_restrict" . "2")
    ("kernel.dmesg_restrict" . "1")
    ("kernel.yama.ptrace_scope" . "1")
    ("kernel.kexec_load_disabled" . "1")
    ("kernel.sysrq" . "176")
    ("net.core.bpf_jit_harden" . "2")
    ("dev.tty.ldisc_autoload" . "0")
    ("fs.protected_fifos" . "2")
    ("fs.protected_regular" . "2")
    ("net.ipv4.conf.all.rp_filter" . "2")
    ("net.ipv4.conf.default.rp_filter" . "2")
    ("net.ipv4.conf.all.accept_redirects" . "0")
    ("net.ipv4.conf.default.accept_redirects" . "0")
    ("net.ipv4.conf.all.send_redirects" . "0")
    ("net.ipv4.conf.all.accept_source_route" . "0")
    ("net.ipv6.conf.all.accept_redirects" . "0")
    ("net.ipv6.conf.default.accept_redirects" . "0")
    ("net.ipv6.conf.all.accept_source_route" . "0")))

(define %hardened-kernel-arguments
  '("slab_nomerge"
    "init_on_alloc=1"
    "page_alloc.shuffle=1"
    "randomize_kstack_offset=on"
    "vsyscall=none"))

(define %blacklisted-modules
  '("dccp" "sctp" "rds" "tipc" "n-hdlc" "ax25" "netrom" "x25" "rose"
    "decnet" "econet" "af_802154" "ipx" "appletalk" "psnap" "p8023" "p8022"
    "can" "atm" "firewire-core" "firewire-ohci" "firewire-sbp2"))

(define (merge-module-blacklist arguments)
  (let* ((prefix "modprobe.blacklist=")
         (listed (filter (lambda (a) (string-prefix? prefix a)) arguments))
         (named (append-map (lambda (a)
                              (string-split (string-drop a (string-length prefix)) #\,))
                            listed))
         (all (delete-duplicates (append named %blacklisted-modules))))
    (append (remove (lambda (a) (string-prefix? prefix a)) arguments)
            (list (string-append prefix (string-join all ","))))))

(define* (open port #:key (proto 'tcp) (from '()) interface)
  (list proto port from interface))

(define (family cidr)
  (if (string-index cidr #\:) "ip6" "ip"))

(define (rule-lines rule)
  (match rule
    ((proto port from interface)
     (let ((dport (string-append (symbol->string proto) " dport "
                                 (number->string port) " accept"))
           (iif (if interface (string-append "iifname \"" interface "\" ") "")))
       (if (null? from)
           (list (string-append iif dport))
           (map (lambda (cidr)
                  (string-append iif (family cidr) " saddr " cidr " " dport))
                from))))))

(define (endpoint-filter endpoint)
  ;; Restrict only local destinations, before Docker rewrites their addresses.
  (match endpoint
    ((host port sources)
     (format #f "    ~a tcp dport ~a ~adrop~%"
             (if (string=? host "0.0.0.0") "fib daddr type local"
                 (string-append "ip daddr " host))
             port
             (if (null? sources) ""
                 (string-append "ip saddr != { " (string-join sources ", ") " } "))))))

(define (input-chain rules endpoints)
  (define (accept endpoint)
    (match endpoint
      ((host port sources)
       (if (null? sources) ""
           (format #f "    ~aip saddr { ~a } tcp dport ~a accept~%"
                   (if (string=? host "0.0.0.0") ""
                       (string-append "ip daddr " host " "))
                   (string-join sources ", ") port)))))
  (string-append
   "  chain input {\n"
   "    type filter hook input priority filter; policy drop;\n"
   "    iif \"lo\" accept\n"
   "    ct state invalid drop\n"
   "    ct state established,related accept\n"
   "    meta l4proto { icmp, ipv6-icmp } accept\n"
   "    udp dport 68 accept\n"
   "    udp dport 546 accept\n"
   (string-concatenate (map accept endpoints))
   (string-concatenate
    (map (lambda (line) (string-append "    " line "\n")) (append-map rule-lines rules)))
   "  }\n"))

(define (ruleset rules endpoints)
  (plain-file
   "dots-firewall.nft"
   (string-append
    "table inet dots\ndelete table inet dots\ntable inet dots {\n"
    (if (null? endpoints) ""
        (string-append
         "  chain applications {\n"
         "    type filter hook prerouting priority -110; policy accept;\n"
         "    iifname \"lo\" accept\n"
         (string-concatenate (map endpoint-filter endpoints))
         "  }\n"))
    (input-chain rules endpoints)
    "}\n")))

(define (firewall-shepherd-service rules endpoints)
  (let ((nft (file-append nftables "/sbin/nft")))
    (shepherd-service
     (provision '(firewall))
     (requirement '())
     (documentation "Load the dots input filter, table inet dots, and only it.")
     (start #~(lambda _
                (zero? (system* #$nft "--file" #$(ruleset rules endpoints)))))
     (stop #~(lambda _
               (system* #$nft "delete" "table" "inet" "dots")
               #f)))))

(define (hardening-services rules endpoints)
  (list (simple-service 'hardened-sysctl sysctl-service-type %hardened-sysctl)
        (service firewall-service-type (list rules endpoints))))

(define firewall-service-type
  (service-type
   (name 'firewall)
   (extensions
    (list (service-extension shepherd-root-service-type
                             (lambda (policy) (list (apply firewall-shepherd-service policy))))
          (service-extension profile-service-type (const (list nftables)))))
   (description "Filter input and application traffic using a single Dots ruleset.")))
