(define-module (dots hardening)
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
            hardening-services))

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

(define (ruleset rules)
  (plain-file "dots-firewall.nft"
              (string-append
               "table inet dots\n"
               "delete table inet dots\n"
               "table inet dots {\n"
               "  chain input {\n"
               "    type filter hook input priority filter; policy drop;\n"
               "    ct state invalid drop\n"
               "    ct state established,related accept\n"
               "    iif \"lo\" accept\n"
               "    meta l4proto { icmp, ipv6-icmp } accept\n"
               "    udp dport 68 accept\n"
               "    udp dport 546 accept\n"
               (string-concatenate
                (map (lambda (line) (string-append "    " line "\n"))
                     (append-map rule-lines rules)))
               "  }\n"
               "}\n")))

(define (firewall-shepherd-service rules)
  (let ((nft (file-append nftables "/sbin/nft")))
    (shepherd-service
     (provision '(firewall))
     (requirement '())
     (documentation "Load the dots input filter, table inet dots, and only it.")
     (start #~(lambda _
                (zero? (system* #$nft "--file" #$(ruleset rules)))))
     (stop #~(lambda _
               (system* #$nft "delete" "table" "inet" "dots")
               #f)))))

(define (hardening-services rules)
  (list (simple-service 'hardened-sysctl sysctl-service-type %hardened-sysctl)
        (simple-service 'firewall shepherd-root-service-type
                        (list (firewall-shepherd-service rules)))
        (simple-service 'nftables-tool profile-service-type (list nftables))))
