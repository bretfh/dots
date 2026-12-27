(define-module (dots site machine)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (gnu)
  #:use-module (gnu system nss)
  #:use-module (gnu system shadow)
  #:use-module (gnu system pam)
  #:use-module ((guix utils) #:select (strip-keyword-arguments))
  #:use-module (gnu packages linux)
  #:use-module (gnu system linux-initrd)
  #:use-module ((dots site input) #:prefix in:)
  #:use-module (dots site services hardening)
  #:use-module (dots site user)
  #:use-module (dots desktop)
  #:use-module (dots desktop login)
  #:use-module (dots desktop mode base)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services desktop)
  #:use-module (gnu services networking)
  #:use-module (gnu machine ssh)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:export (machine machine-applications home-only? define-machine <machine> <workstation> <nonguix-workstation> <guest> with-nonguix-substitutes
            machine-host-name
            machine-locale machine-timezone machine-keyboard
            machine-kernel machine-initrd machine-firmware machine-bootloader
            machine-file-systems machine-swap-devices
            machine-users machine-groups system-groups
            machine-packages machine-services machine-base-services machine-session-packages collect-session-packages
            machine-package-groups machine-desktop-services
            machine-name-service-switch
            machine-kernel-arguments
            machine-firewall application-endpoints
            machine-address
            machine-ssh
            machine-keyboard-layout
            machine->operating-system
            machine-home))

(define-class <machine> ()
  (host #:init-keyword #:host #:init-value #f #:getter declared-host)
  (users #:init-keyword #:users #:init-value '() #:getter declared-users)
  (locale #:init-keyword #:locale #:init-value "en_US.utf8" #:getter declared-locale)
  (timezone #:init-keyword #:timezone #:init-value "Etc/UTC" #:getter declared-timezone)
  (keyboard #:init-keyword #:keyboard #:init-value in:%default-keyboard #:getter declared-keyboard)
  (kernel #:init-keyword #:kernel #:init-value #f #:getter declared-kernel)
  (initrd #:init-keyword #:initrd #:init-value #f #:getter declared-initrd)
  (firmware #:init-keyword #:firmware #:init-value #f #:getter declared-firmware)
  (bootloader #:init-keyword #:bootloader #:init-value #f #:getter declared-bootloader)
  (file-systems #:init-keyword #:file-systems #:init-value #f #:getter declared-file-systems)
  (swap-devices #:init-keyword #:swap-devices #:init-value '() #:getter declared-swap-devices)
  (name-service-switch #:init-keyword #:name-service-switch #:init-value %mdns-host-lookup-nss #:getter declared-name-service-switch)
  (kernel-arguments #:init-keyword #:kernel-arguments #:init-value '() #:getter declared-kernel-arguments)
  (firewall #:init-keyword #:firewall #:init-value '() #:getter declared-firewall)
  (base-services #:init-keyword #:base-services #:init-value #f #:getter declared-base-services)
  (package-groups #:init-keyword #:package-groups #:init-value '() #:getter declared-package-groups)
  (packages #:init-keyword #:packages #:init-value '() #:getter extra-packages)
  (services #:init-keyword #:services #:init-value '() #:getter extra-services)
  (applications #:init-keyword #:applications #:init-value '() #:getter machine-applications)
  (address #:init-keyword #:address #:init-value #f #:getter machine-address))

(define-generic machine-host-name)
(define-method (machine-host-name (m <machine>))
  "Return the host name used to select this machine."
  (declared-host m))

(define (home-only? m)
  "A site may define a Home before choosing an OS or a hardware class."
  (not (resolve machine-bootloader m)))

;; For hosts with their own GOOPS methods, bind the instance and its class
;; together. The superclass supplies the shared policy and user membership.
(define-syntax define-machine
  (lambda (stx)
    (syntax-case stx ()
      ((_ name parent arg ...)
       (identifier? #'name)
       (let ((id (syntax->datum #'name)))
         (with-syntax ((class (datum->syntax #'name (symbol-append '< id '>)))
                       (host (symbol->string id)))
           #'(begin
               (define-class class (parent))
               (define name (machine #:class class #:host host arg ...)))))))))

(define-generic machine-locale)
(define-generic machine-timezone)
(define-generic machine-keyboard)
(define-generic machine-kernel)
(define-generic machine-initrd)
(define-generic machine-firmware)
(define-generic machine-bootloader)
(define-generic machine-file-systems)
(define-generic machine-swap-devices)
(define-generic machine-name-service-switch)
(define-generic machine-kernel-arguments)
(define-generic machine-firewall)
(define-generic machine-base-services)
(define-generic machine-users)
(define-generic machine-package-groups)
(define-method (machine-package-groups (m <machine>))
  "Group System packages by the reason they were requested."
  (declared-package-groups m))
(define-generic machine-packages)

(define-generic machine-session-packages)
(define-method (machine-session-packages (m <machine>))
  "Return the graphical login packages required by members of M."
  (if (home-only? m) '() (collect-session-packages m)))

(define (machine-desktops m)
  (filter-map (lambda (u)
                (let ((d (resolve user-components u m))) (and (desktop? d) d)))
              (resolve machine-users m)))

(define (collect-session-packages m)
  "Use one login entry per package, even when users have different overrides."
  (let ((entries
         (append-map
          (lambda (d)
            (filter-map
             (lambda (s)
               (let ((pkg (resolve component-session s d)))
                 (and pkg (list pkg s (session-overrides d s)))))
             (desktop-compositors d)))
          (machine-desktops m))))
    (map (lambda (pkg)
           (let ((custom (find (lambda (e) (and (equal? pkg (car e)) (pair? (third e)))) entries)))
             (if custom (login-package pkg (second custom)) pkg)))
         (delete-duplicates (map car entries)))))

(define-generic machine-services)
(define-generic machine-groups)
(define-generic machine-ssh)

(define-method (machine-locale (m <machine>))
  "Select the System locale."
  (declared-locale m))
(define-method (machine-timezone (m <machine>))
  "Choose the System time zone."
  (declared-timezone m))
(define-method (machine-keyboard (m <machine>))
  "Return the keyboard layout for the console and bootloader."
  (declared-keyboard m))
(define-method (machine-kernel (m <machine>))
  "Select the kernel package."
  (or (declared-kernel m) linux-libre))
(define-method (machine-initrd (m <machine>))
  "Choose the procedure that builds the initial RAM disk."
  (or (declared-initrd m) base-initrd))
(define-method (machine-firmware (m <machine>))
  "Return firmware packages needed at boot."
  (or (declared-firmware m) %base-firmware))
(define-method (machine-bootloader (m <machine>))
  "Choose a bootloader or return #f for a Home-only machine."
  (declared-bootloader m))
(define-method (machine-file-systems (m <machine>))
  "Return mounts in addition to the Guix base file systems."
  (or (declared-file-systems m) '()))
(define-method (machine-swap-devices (m <machine>))
  "Return swap devices."
  (declared-swap-devices m))
(define-method (machine-name-service-switch (m <machine>))
  "Choose how the System resolves host and account names."
  (declared-name-service-switch m))
(define-method (machine-kernel-arguments (m <machine>))
  "Return additional kernel arguments."
  (declared-kernel-arguments m))
(define-method (machine-firewall (m <machine>))
  "Return explicit exceptions to the input policy."
  (declared-firewall m))
(define-method (machine-base-services (m <machine>))
  "Choose the Guix service set that site services extend."
  (or (declared-base-services m) (if (home-only? m) '() %base-services)))
(define-method (machine-users (m <machine>))
  "Return the accounts declared on this machine."
  (declared-users m))
(define-method (machine-packages (m <machine>))
  "Return package requests contributed to the System on M."
  (delete-duplicates
   (append (resolve machine-session-packages m)
           (resolve-packages (append-map component-packages (resolve machine-applications m)))
           (resolve-packages (extra-packages m))
           (group-packages (resolve machine-package-groups m)))))

(define (ipv4-source? address)
  (and (string? address)
       (let ((parts (string-split address #\/)))
         (and (false-if-exception (inet-pton AF_INET (car parts)))
              (or (null? (cdr parts))
                  (and (= 2 (length parts))
                       (not (string-null? (cadr parts)))
                       (string-every char-set:ascii (cadr parts))
                       (string-every char-numeric? (cadr parts))
                       (<= (string->number (cadr parts)) 32)))))))

(define (application-endpoints m)
  "Resolve each TCP listener and its permitted IPv4 sources together."
  (define apps (resolve machine-applications m))
  (define names (map component-name apps))
  (define endpoints '())
  (unless (= (length names) (length (delete-duplicates names)))
    (error "duplicate system applications" names))
  (for-each
   (lambda (app)
     (unless (is-a? app <system-application>) (error "invalid System application" app))
     (let ((endpoint (component-listener app)))
       (when (and (not endpoint) (pair? (component-access app)))
         (error "application access needs a listener" (component-name app)))
       (when endpoint
         (let ((host (car endpoint)) (port (cadr endpoint)) (sources (component-access app)))
           (unless (and (string? host) (false-if-exception (inet-pton AF_INET host))
                        (integer? port) (exact? port) (<= 1 port 65535))
             (error "expected an IPv4 address and TCP port" endpoint))
           (unless (and (list? sources) (every ipv4-source? sources))
             (error "expected a list of IPv4 client addresses or networks" sources))
           (unless (eq? (string-prefix? "127." host) (null? sources))
             (error "use #:access for a network listener, omit it for loopback" host sources))
           (when (any (lambda (e)
                        (and (= port (cadr e))
                             (or (equal? host (car e))
                                 (member "0.0.0.0" (list host (car e))))))
                      endpoints)
             (error "overlapping listeners" endpoint names))
           (set! endpoints (cons (list host port sources) endpoints))))))
   apps)
  (reverse endpoints))

(define (application-services m base)
  "Resolve requirements after the whole machine-services method chain has run."
  (define components
    (delete-duplicates
     (append (resolve machine-applications m)
             (append-map (lambda (u)
                           (let ((d (resolve user-components u m)))
                             (if d (desktop-active d) '())))
                         (resolve machine-users m)))
     eq?))
  (define (add s result)
    (let ((prev (find (lambda (x) (eq? (service-kind s) (service-kind x))) (append base result))))
      (cond ((not prev) (cons s result))
            ((equal? (service-value s) (service-value prev)) result)
            (else (error "conflicting component System services" (service-type-name (service-kind s)))))))
  (let* ((provided (fold-right add '()
                               (append-map (lambda (c) (resolve component-system-services c m))
                                           components)))
         (installed (map service-kind (append base provided)))
         ;; Every declared login needs a runtime directory. Never instantiate a
         ;; user's Home (including file imports) while building the System.
         (required (delete-duplicates
                    (append (if (null? (resolve machine-users m)) '() (list elogind-service-type))
                            (append-map component-system-dependencies components))
                    eq?)))
    (append (map (lambda (kind) (service kind))
                 (remove (lambda (kind) (memq kind installed)) required))
            provided)))

(define-method (machine-services (m <machine>))
  "Contribute System services. Application requirements are resolved after dispatch."
  (append (extra-services m)
          (machine-desktop-services m)
          (resolve machine-base-services m)))

(define-method (machine-ssh (m <machine>))
  "How `guix deploy' reaches M."
  (machine-ssh-configuration
   (host-name (machine-address m))
   (system "x86_64-linux")
   (user "root")))

;;; A user states the groups it needs to exist. Only the ones guix does not
;;; already provide are declared here; a machine adds any its own services
;;; require.
(define-method (machine-groups (m <machine>))
  "Return additional System groups for local accounts."
  (let ((base (map user-group-name %base-groups)))
    (filter-map (lambda (n)
                  (and (not (member n base))
                       (user-group (name n) (system? #t))))
                (delete-duplicates
                 (append-map (lambda (u) (resolve user-groups u m)) (resolve machine-users m))))))

(define (system-groups m base services)
  "Declare requested supplementary groups only when no service provides them."
  (define supplied
    (filter-map (lambda (x) (and (user-group? x) (user-group-name x)))
      (append-map
       (lambda (s)
         (append-map
          (lambda (ext)
            (if (eq? (service-extension-target ext) account-service-type)
                ((service-extension-compute ext) (service-value s)) '()))
          (service-type-extensions (service-kind s))))
       services)))
  (let ((known (append supplied (map user-group-name base))))
    (append base (remove (lambda (g) (member (user-group-name g) known))
                         (resolve machine-groups m)))))

(define (machine-keyboard-layout m)
  (let ((k (resolve machine-keyboard m)))
    (keyboard-layout (in:keyboard-layout k) #:options (in:keyboard-options k))))

(define (machine-home m user) (user->home user m))

(define-generic machine->operating-system)

;;; Archetypes. They live here, beside <machine>, because a class whose
;;; parent is in another module does not survive guix's config loader when two
;;; siblings are imported together.

(define-class <workstation> (<machine>))

(define-class <nonguix-workstation> (<workstation>))

(define (nongnu-linux name)
  (module-ref (resolve-interface '(nongnu packages linux)) name))

;; Only the explicitly selected subclass resolves Nonguix.
(define-method (machine-kernel (m <nonguix-workstation>))
  (or (declared-kernel m) (nongnu-linux 'linux)))
(define-method (machine-initrd (m <nonguix-workstation>))
  (or (declared-initrd m)
      (module-ref (resolve-interface '(nongnu system linux-initrd)) 'microcode-initrd)))
(define-method (machine-firmware (m <nonguix-workstation>))
  (or (declared-firmware m)
      (map nongnu-linux '(iwlwifi-firmware sof-firmware linux-firmware))))

(define-method (machine-base-services (m <workstation>))
  (or (declared-base-services m) %desktop-services))

(define-method (machine-bootloader (m <workstation>))
  (or (next-method)
      (bootloader-configuration
       (bootloader grub-efi-bootloader)
       (targets '("/boot/efi"))
       (keyboard-layout (machine-keyboard-layout m)))))

(define* (with-nonguix-substitutes services #:key (urls '()) (keys '()))
  "Add Nonguix and any site cache URLs and signing KEYS to the Guix service."
  (modify-services services
    (guix-service-type config =>
      (guix-configuration
       (inherit config)
       (substitute-urls
        (delete-duplicates
         (append urls (cons "https://substitutes.nonguix.org"
                            (guix-configuration-substitute-urls config)))))
       (authorized-keys
        (delete-duplicates
         (append keys (cons (local-file "services/keys/nonguix.pub")
                            (guix-configuration-authorized-keys config)))))))))

(define (%desktop-pam m)
  (delete-duplicates
   (append-map (lambda (u)
                 (let ((d (resolve user-components u m)))
                   (if d (desktop-pam d) '())))
               (resolve machine-users m))))

(define (%desktop-etc-files m)
  (let ((seen '()))
    (for-each
     (lambda (u)
       (let ((d (resolve user-components u m)))
         (for-each
          (lambda (entry)
            (let ((old (assoc (car entry) seen)))
              (cond ((not old) (set! seen (cons (list (car entry) (user-name u) entry) seen)))
                    ((not (equal? entry (third old)))
                     (error "conflicting /etc file" (car entry) (second old) (user-name u))))))
          (if d (desktop-etc-files d) '()))))
     (resolve machine-users m))
    (map third (reverse seen))))

(define (%desktop-udev-rules m)
  (delete-duplicates
   (append-map (lambda (u)
                 (let ((d (resolve user-components u m)))
                   (mode-udev-rules d (user-remaps u))))
               (resolve machine-users m))))

(define (machine-desktop-services m)
  "Collect each user's System contributions."
  (let ((pam (%desktop-pam m)) (files (%desktop-etc-files m))
        (rules (%desktop-udev-rules m)))
    (filter identity
            (list (and (pair? pam)
                       (simple-service 'desktop-pam pam-root-service-type
                                       (map unix-pam-service pam)))
                  (and (pair? files) (simple-service 'desktop-etc etc-service-type files))
                  (and (pair? rules)
                       (udev-rules-service 'desktop-modes
                                           (udev-rule "70-dots-remaps.rules"
                                                      (string-concatenate rules))))))))

(define-method (machine-services (m <nonguix-workstation>))
  (with-nonguix-substitutes (next-method)))

(define-class <guest> (<machine>))

(define-method (machine-kernel-arguments (m <guest>))
  (cons "console=ttyS0,115200" (next-method)))

(define-method (machine-bootloader (m <guest>))
  (or (next-method)
      (bootloader-configuration
       (bootloader grub-bootloader)
       (targets '("/dev/vda"))
       (terminal-outputs '(console serial_0)))))

(define-method (machine-file-systems (m <guest>))
  ;; Guix qcow2 images label the root partition Guix_image.
  (or (declared-file-systems m)
      (list (file-system
              (mount-point "/")
              (device (file-system-label "Guix_image"))
              (type "ext4")))))

(define-method (machine-base-services (m <guest>))
  (or (declared-base-services m)
      (cons (service dhcpcd-service-type) (next-method))))

(define* (machine #:key (class <machine>) host (users '()) (applications '())
                  #:allow-other-keys #:rest args)
  "Declare a machine. Its class and any site-defined slots supply the policy."
  (check-keywords args)
  (unless (and (string? host) (not (string-null? host)))
    (error "machine needs #:host"))
  (unless (and (list? users) (every (lambda (u) (is-a? u <user>)) users))
    (error "expected users" users))
  (unless (and (is-a? class <class>) (memq <machine> (class-precedence-list class)))
    (error "expected <machine> subclass" class))
  (unless (and (list? applications)
               (every (lambda (app) (is-a? app <system-application>)) applications))
    (error "expected System applications" applications))
  (let* ((init (strip-keyword-arguments '(#:class) args))
         (m (apply make-site-object class init)))
    (when (and (home-only? m)
               (or (machine-address m) (pair? (extra-packages m)) (pair? (declared-package-groups m))
                   (pair? (extra-services m)) (pair? applications)
                   (declared-base-services m) (declared-file-systems m)
                   (pair? (declared-swap-devices m)) (pair? (declared-firewall m))))
      (error "System configuration requires a bootloader or bootable class" host))
    m))

(define-method (machine->operating-system (m <machine>))
  "Construct a Guix System from the machine's effective policy and components."
  (with-resolution
    (when (home-only? m) (error "Home-only machine" (machine-host-name m)))
    (let* ((policy (hardening-services (resolve machine-firewall m)
                                       (resolve application-endpoints m)))
           (base (append policy (resolve machine-services m)))
           (collected (append (application-services m base) base)))
      (operating-system
        (host-name (resolve machine-host-name m))
        (timezone (resolve machine-timezone m))
        (locale (resolve machine-locale m))
        (keyboard-layout (machine-keyboard-layout m))
        (kernel (resolve machine-kernel m))
        (kernel-arguments
         (merge-module-blacklist
          (delete-duplicates
           (append %hardened-kernel-arguments (resolve machine-kernel-arguments m)
                   %default-kernel-arguments))))
        (initrd (resolve machine-initrd m))
        (firmware (resolve machine-firmware m))
        (bootloader (resolve machine-bootloader m))
        (file-systems (append (resolve machine-file-systems m) %base-file-systems))
        (swap-devices (resolve machine-swap-devices m))
        (name-service-switch (resolve machine-name-service-switch m))
        (groups (system-groups m %base-groups collected))
        (users (append (map (lambda (u) (user->account u m)) (resolve machine-users m))
                       %base-user-accounts))
        (packages (delete-duplicates (append (resolve machine-packages m) %base-packages)))
        (services collected)))))
