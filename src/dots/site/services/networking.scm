;;; A libvirt NAT network. Addresses and DHCP reservations belong to the site.
(define-module (dots site services networking)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu packages virtualization)
  #:use-module (guix gexp)
  #:use-module (srfi srfi-1)
  #:use-module (gnu packages networking)
  #:export (libvirt-network-services tcp-forward-service))

(define (network-start name fields)
  #~(lambda _
      (define virsh #$(file-append libvirt "/bin/virsh"))
      (define uri "qemu:///system")
      (define (query . args)
        (let* ((port (apply (@ (ice-9 popen) open-pipe*) OPEN_READ
                            virsh "-c" uri args))
               (output ((@ (ice-9 textual-ports) get-string-all) port)))
          (and (zero? ((@ (ice-9 popen) close-pipe) port))
               (string-trim-both output))))
      (define (update action)
        (zero? (system* virsh "-c" uri action #$name)))
      (define (define-network known)
        ;; Libvirt assigns a UUID on first definition and requires it on
        ;; subsequent definitions. Preserve it without cycling a live bridge.
        (let* ((exists? (member #$name (string-split known #\newline)))
               (uuid (and exists? (query "net-uuid" #$name))))
          (when (and exists? (not uuid))
            (error "could not read libvirt network UUID" #$name))
          (let ((port ((@ (ice-9 popen) open-pipe*) OPEN_WRITE
                       virsh "-c" uri "net-define" "/dev/stdin")))
            ((@ (sxml simple) sxml->xml)
             (cons 'network (if uuid (cons (list 'uuid uuid) '#$fields) '#$fields))
             port)
            (zero? ((@ (ice-9 popen) close-pipe) port)))))
      ;; Shepherd can start the daemon before it accepts requests.
      ;; Retry only the readiness check, never a mutation.
      (let wait ((remaining 15))
        (let ((known (and (file-exists? "/var/run/libvirt/libvirt-sock")
                          (query "net-list" "--all" "--name"))))
          (cond
           (known
            (and (define-network known)
                 (update "net-autostart")
                 (let ((active (query "net-list" "--name")))
                   (and active
                        (if (member #$name (string-split active #\newline))
                            #t (update "net-start"))))))
           ((zero? remaining) (error "libvirtd did not become ready" #$name))
           (else (sleep 1) (wait (- remaining 1))))))))

(define* (libvirt-network-services #:key name bridge gateway netmask
                               dhcp-start dhcp-end (leases '()))
  "Declare a NAT network. Each lease contains a host name, MAC and IP."
  (define (host name mac address)
    `(host (@ (mac ,mac) (name ,name) (ip ,address))))
  (unless (every (lambda (s) (and (string? s) (not (string-null? s))))
                 (list name bridge gateway netmask dhcp-start dhcp-end))
    (error "expected network name, bridge, gateway, netmask and DHCP range"))
  (let ((id (string->symbol (string-append name "-network")))
        (fields `((name ,name)
                  (forward (@ (mode "nat")))
                  (bridge (@ (name ,bridge) (stp "on") (delay "0")))
                  (ip (@ (address ,gateway) (netmask ,netmask))
                      (dhcp (range (@ (start ,dhcp-start) (end ,dhcp-end)))
                            ,@(map (lambda (entry) (apply host entry)) leases))))))
    (list
     (simple-service
      id shepherd-root-service-type
      (list
       (shepherd-service
        (provision (list id))
        (requirement '(libvirtd))
        (one-shot? #t)
        (documentation (string-append "Configure the " name " libvirt NAT network."))
        (start (network-start name fields))
        (stop #~(const #f))))))))

(define (socat-shepherd-service name listen lan-port target-host target-port)
  (shepherd-service
   (provision (list name))
   (requirement '(networking))
   (documentation
    (string-append "TCP forward " listen ":"
                   (number->string lan-port)
                   " -> " target-host ":"
                   (number->string target-port)))
   (start #~(make-forkexec-constructor
             (list #$(file-append socat "/bin/socat")
                   "-d"
                   (string-append "TCP-LISTEN:"
                                  #$(number->string lan-port)
                                  ",bind=" #$listen ",fork,reuseaddr")
                   (string-append "TCP:"
                                  #$target-host ":"
                                  #$(number->string target-port)))
             #:log-file (string-append "/var/log/"
                                       #$(symbol->string name)
                                       ".log")))
   (stop #~(make-kill-destructor))
   (respawn? #t)))

(define* (tcp-forward-service #:key name listen port target target-port)
  "Forward TCP from an explicitly selected host address to TARGET."
  (unless (and (symbol? name) (string? listen) (string? target)
               (integer? port) (integer? target-port)
               (<= 1 port 65535) (<= 1 target-port 65535))
    (error "invalid TCP forward" name listen port target target-port))
  (simple-service name shepherd-root-service-type
                  (list (socat-shepherd-service name listen port target target-port))))
