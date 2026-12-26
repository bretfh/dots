(define-module (dots site machine)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (gnu)
  #:use-module (gnu system nss)
  #:use-module (gnu system shadow)
  #:use-module (gnu system pam)
  #:use-module (gnu home)
  #:use-module ((gnu home services shepherd) #:select (home-shepherd-service-type))
  #:use-module (gnu packages linux)
  #:use-module (gnu system linux-initrd)
  #:use-module ((dots site input) #:prefix in:)
  #:use-module (dots site services hardening)
  #:use-module (dots site user)
  #:use-module (dots desktop)
  #:use-module (dots desktop login)
  #:use-module (dots desktop profile base)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services desktop)
  #:use-module (gnu services networking)
  #:use-module (gnu machine ssh)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:export (machine machine-applications home-only? system-base guest-system workstation-system hardened machine-input-policy define-machine <machine> <workstation> <nonguix-workstation> <guest> with-nonguix-substitutes
            machine-host-name
            machine-locale machine-timezone machine-keyboard
            machine-kernel machine-initrd machine-firmware machine-bootloader
            machine-file-systems machine-swap-devices
            machine-users machine-groups system-groups
            machine-packages machine-services machine-session-packages collect-session-packages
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
  (system #:init-keyword #:system #:init-value #f #:getter system-base)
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
  (not (or (system-base m) (machine-bootloader m))))

;; For hosts with their own GOOPS methods, bind the instance and its class
;; together. The superclass supplies the shared policy and user membership.
(define-syntax define-machine
  (lambda (stx)
    (syntax-case stx ()
      ((_ name parent)
       #'(define-machine name parent #:address #f))
      ((_ name parent #:address address)
       (identifier? #'name)
       (let ((id (syntax->datum #'name)))
         (with-syntax ((class (datum->syntax #'name (symbol-append '< id '>)))
                       (host (symbol->string id)))
           #'(begin
               (define-class class (parent))
               (define-method (machine-host-name (m class)) host)
               (define name (make class #:address address)))))))))


(define-generic machine-locale)
(define-generic machine-timezone)
(define-generic machine-keyboard)
(define-generic machine-kernel)
(define-generic machine-initrd)
(define-generic machine-firmware)
(define-generic machine-bootloader)
(define-method (machine-bootloader (m <machine>))
  "Choose the bootloader configuration when creating an OS."
  (and (system-base m) (operating-system-bootloader (system-base m))))
(define-generic machine-file-systems)
(define-generic machine-swap-devices)
(define-generic machine-users)
(define-generic machine-package-groups)
(define-method (machine-package-groups (m <machine>))
  "Group System packages by the reason they were requested."
  '())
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
(define-generic machine-name-service-switch)
(define-generic machine-kernel-arguments)
(define-generic machine-groups)
(define-generic machine-ssh)
(define-generic machine-firewall)

(define-method (machine-locale (m <machine>))
  "Select the system locale when constructing a new OS."
  (if (system-base m) (operating-system-locale (system-base m)) "en_US.utf8"))
(define-method (machine-timezone (m <machine>))
  "Choose a timezone when constructing a new OS. An inherited OS keeps its own timezone."
  (if (system-base m) (operating-system-timezone (system-base m)) "Etc/UTC"))
(define-method (machine-keyboard      (m <machine>))
  "Return the keyboard layout for the console and bootloader."
  in:%default-keyboard)
(define-method (machine-kernel (m <machine>))
  "Return the kernel package for a new OS."
  (if (system-base m) (operating-system-kernel (system-base m)) linux-libre))
(define-method (machine-initrd        (m <machine>))
  "Choose the procedure that builds the initial RAM disk."
  base-initrd)
(define-method (machine-firmware      (m <machine>))
  "Return firmware packages needed to boot a new OS."
  %base-firmware)
(define-method (machine-file-systems  (m <machine>))
  "Return file-system records to mount on a newly constructed OS."
  '())
(define-method (machine-swap-devices  (m <machine>))
  "Return swap devices for a new OS."
  '())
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

(define (needs-user-shepherd? u m)
  "Check for an explicit Home Shepherd or a service that extends it."
  (any (lambda (s)
         (let ((type (service-kind s)))
           (or (eq? type home-shepherd-service-type)
               (any (lambda (ext)
                      (eq? (service-extension-target ext) home-shepherd-service-type))
                    (service-type-extensions type)))))
       (resolve user-services u m)))

(define (application-services m base)
  "Add each missing service dependency once."
  (define apps (resolve machine-applications m))
  (define sessions
    (delete-duplicates (append-map desktop-compositors (machine-desktops m)) eq?))
  (define (add s result)
    (let ((prev (find (lambda (x) (eq? (service-kind s) (service-kind x))) (append base result))))
      (cond ((not prev) (cons s result))
            ((equal? (service-value s) (service-value prev)) result)
            (else (error "conflicting session System services" (service-type-name (service-kind s)))))))
  (resolve application-endpoints m)
  (let* ((provided (fold-right add
                               (append-map (lambda (app) (resolve component-system-services app m)) apps)
                               (append-map (lambda (s) (resolve component-system-services s m)) sessions)))
         (installed (map service-kind (append base provided)))
         ;; The user Shepherd needs a runtime directory on first login.
         ;; Let PAM and elogind manage its lifetime on a bare System too.
         (login (if (or (memq elogind-service-type installed)
                        (not (any (lambda (u) (needs-user-shepherd? u m))
                                  (resolve machine-users m))))
                    '() (list elogind-service-type)))
         (required (delete-duplicates
                    (append login (append-map component-system-dependencies (append apps sessions)))
                    eq?)))
    (append (map (lambda (kind) (service kind))
                 (remove (lambda (kind) (memq kind installed)) required))
            provided)))

(define-method (machine-services (m <machine>))
  "Return System service contributions for M, including those from user sessions."
  (let ((base (append (extra-services m)
                      (machine-desktop-services m)
                      (cond ((system-base m) (operating-system-user-services (system-base m)))
                            ((is-a? m <workstation>) %desktop-services)
                            ((home-only? m) '())
                            (else %base-services)))))
    (append (application-services m base) base)))
(define-method (machine-name-service-switch (m <machine>))
  "Choose how a new OS resolves host and account names."
  %mdns-host-lookup-nss)
(define-method (machine-kernel-arguments    (m <machine>))
  "Return additional kernel arguments for a new OS."
  '())
(define-method (machine-firewall            (m <machine>))
  "Return explicit access rules for the machine input policy."
  '())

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
  (let ((k (machine-keyboard m)))
    (keyboard-layout (in:keyboard-layout k) #:options (in:keyboard-options k))))

(define (machine-home m user) (user->home user m))

(define-generic machine->operating-system)
(define* (hardened os #:key (rules '()) (endpoints '()))
  "Return OS with the Dots kernel, sysctl and input firewall policy.
Apply once to a native OS. RULES are explicit inbound exceptions."
  (when (any (lambda (s) (eq? 'hardened-sysctl (service-type-name (service-kind s))))
             (operating-system-user-services os))
    (error "Dots hardening already applied" (operating-system-host-name os)))
  (operating-system
    (inherit os)
    (kernel-arguments
     (merge-module-blacklist
      (delete-duplicates
       (append %hardened-kernel-arguments (operating-system-user-kernel-arguments os)))))
    (services (append (hardening-services rules endpoints)
                      (operating-system-user-services os)))))

(define (class-base m)
  ;; Only the class-based entry point asks hardware methods. All following
  ;; stages extend a native OS, including when supplied directly by a site.
  (operating-system
    (host-name (machine-host-name m))
    (timezone (machine-timezone m))
    (locale (machine-locale m))
    (keyboard-layout (machine-keyboard-layout m))
    (kernel (machine-kernel m))
    (kernel-arguments (append (machine-kernel-arguments m) %default-kernel-arguments))
    (initrd (machine-initrd m))
    (firmware (machine-firmware m))
    (bootloader (machine-bootloader m))
    (file-systems (append (machine-file-systems m) %base-file-systems))
    (swap-devices (machine-swap-devices m))
    (services '())
    (name-service-switch (machine-name-service-switch m))))

;;; Archetypes. They live here, beside <machine>, because a class whose
;;; parent is in another module does not survive guix's config loader when two
;;; siblings are imported together.

(define-class <workstation> (<machine>))

(define-class <nonguix-workstation> (<workstation>))

(define (nongnu-linux name)
  (module-ref (resolve-interface '(nongnu packages linux)) name))

;; Only the explicitly selected subclass resolves Nonguix.
(define-method (machine-kernel (m <nonguix-workstation>)) (nongnu-linux 'linux))
(define-method (machine-initrd (m <nonguix-workstation>))
  (module-ref (resolve-interface '(nongnu system linux-initrd)) 'microcode-initrd))
(define-method (machine-firmware (m <nonguix-workstation>))
  (map nongnu-linux '(iwlwifi-firmware sof-firmware linux-firmware)))

(define-method (machine-session-packages (m <workstation>))
  (collect-session-packages m))

(define-method (machine-bootloader (m <workstation>))
  (bootloader-configuration
   (bootloader grub-efi-bootloader)
   (targets '("/boot/efi"))
   (keyboard-layout (machine-keyboard-layout m))))

(define (with-nonguix-substitutes services)
  (modify-services services
    (guix-service-type config =>
      (guix-configuration
       (inherit config)
       (substitute-urls
        (cons "https://substitutes.nonguix.org" %default-substitute-urls))
       (authorized-keys
        (cons (local-file "services/keys/nonguix.pub")
              %default-authorized-guix-keys))))))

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
                   (profile-udev-rules d (user-remaps u))))
               (resolve machine-users m))))

(define (machine-desktop-services m)
  "Collect each user's System contributions, also for an inherited Guix OS."
  (let ((pam (%desktop-pam m)) (files (%desktop-etc-files m))
        (rules (%desktop-udev-rules m)))
    (filter identity
            (list (and (pair? pam)
                       (simple-service 'desktop-pam pam-root-service-type
                                       (map unix-pam-service pam)))
                  (and (pair? files) (simple-service 'desktop-etc etc-service-type files))
                  (and (pair? rules)
                       (udev-rules-service 'desktop-profiles
                                           (udev-rule "70-dots-remaps.rules"
                                                      (string-concatenate rules))))))))

(define-method (machine-services (m <nonguix-workstation>))
  (with-nonguix-substitutes (next-method)))

(define-class <guest> (<machine>))

(define-method (machine-kernel-arguments (m <guest>)) '("console=ttyS0,115200"))

(define-method (machine-bootloader (m <guest>))
  (bootloader-configuration
   (bootloader grub-bootloader)
   (targets '("/dev/vda"))
   (terminal-outputs '(console serial_0))))

(define-method (machine-file-systems (m <guest>))
  ;; `guix system image -t qcow2' labels the root partition "Guix_image"
  ;; regardless of what is declared, so `guix deploy' can verify it.
  (list (file-system
          (mount-point "/")
          (device (file-system-label "Guix_image"))
          (type "ext4"))))

(define-method (machine-services (m <guest>))
  (if (system-base m) (next-method)
      (cons (service dhcpcd-service-type) (next-method))))

(define* (machine #:key (class <machine>) host (users '()) system address
                  (packages '()) (services '()) (applications '()) #:rest args)
  "Declare HOST. Supply a Guix SYSTEM or a bootable CLASS for system builds."
  (check-keywords args)
  (unless (and (string? host) (not (string-null? host)))
    (error "machine needs #:host"))
  (unless (and (list? users) (every (lambda (u) (is-a? u <user>)) users))
    (error "expected users" users))
  (when (and system (not (operating-system? system)))
    (error "expected a Guix operating system" system))
  (unless (is-a? class <class>) (error "expected machine class" class))
  (unless (memq <machine> (class-precedence-list class)) (error "expected <machine> subclass" class))
  (unless (and (list? applications)
               (every (lambda (app) (is-a? app <system-application>)) applications))
    (error "expected System applications" applications))
  (let ((m (make class #:host host #:users users #:system system #:applications applications
                 #:address address #:packages packages #:services services)))
    (when (and (home-only? m) (or address (pair? packages) (pair? services) (pair? applications)))
      (error "machine packages, services and deployment require #:system or a System class" host))
    m))

(define* (guest-system #:key host (timezone "Etc/UTC"))
  "Return a native Guix guest with a serial console, DHCP and image root."
  (let ((base (class-base (machine #:host host #:class <guest>))))
    (operating-system (inherit base) (timezone timezone)
                      (services (cons (service dhcpcd-service-type) %base-services)))))

(define* (workstation-system #:key host file-systems (timezone "Etc/UTC") bootloader)
  "Return a native Guix desktop OS with explicit disks and optional bootloader."
  (let ((loader bootloader) (base (class-base (machine #:host host #:class <workstation>))))
    (operating-system (inherit base) (timezone timezone)
                      (bootloader (or loader (operating-system-bootloader base)))
                      (file-systems (append file-systems %base-file-systems))
                      (services %desktop-services))))

(define (machine-input-policy m)
  "Describe the Dots input policy, leaving external rules to the supplied OS."
  (cond ((home-only? m) #f)
        ((or (not (system-base m)) (pair? (resolve machine-firewall m))
             (any (lambda (s) (eq? 'hardened-sysctl (service-type-name (service-kind s))))
                  (operating-system-user-services (system-base m)))) "drop")
        (else "inherited (unverified)")))

(define-method (machine->operating-system (m <machine>))
  "Construct a Guix OS. An explicit #:system owns hardware, locale and
kernel policy. The class still contributes users, packages and services."
  (when (home-only? m) (error "Home-only host needs #:system" (machine-host-name m)))
  (let* ((base (or (system-base m) (class-base m)))
         (collected (resolve machine-services m))
         (rules (resolve machine-firewall m))
         (endpoints (resolve application-endpoints m))
         (os (operating-system
               (inherit base)
               (host-name (machine-host-name m))
               (groups (system-groups m (operating-system-groups base) collected))
               (users (append (map (lambda (u) (user->account u m)) (resolve machine-users m))
                              (operating-system-users base)))
               (packages (delete-duplicates
                          (append (resolve machine-packages m) (operating-system-packages base))))
               (services collected))))
    (cond
     ((not (system-base m)) (hardened os #:rules rules #:endpoints endpoints))
     ((and (null? rules) (null? endpoints)) os)
     ((any (lambda (s) (eq? 'firewall (service-type-name (service-kind s)))) collected)
      (error "conflicting firewall policies on supplied System" (machine-host-name m)))
     (else
      (operating-system
        (inherit os)
        (services (append (firewall-services (and (pair? rules) rules) endpoints)
                          collected)))))))
