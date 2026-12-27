;;; Counterexamples from the review. Exercise public values and native Guix records.
(use-modules (dots) (dots tools inspect) (dots tools commands)
             (dots desktop) (dots desktop login) (dots component agent base)
             (gnu system) (gnu bootloader) (gnu services) (gnu services docker) (gnu services containers)
             (guix gexp) (guix packages) (oop goops) (srfi srfi-1) (srfi srfi-64))
(test-begin "contracts")
(define (topic i name)
  (vector-ref (assq-ref (explain-report i name) 'matches) 0))
(define host (machine #:host "cache" #:class <guest> #:packages '("hello")))
(define os (machine->operating-system host))
(define (target os)
  (list->vector (bootloader-configuration-targets (operating-system-bootloader os))))
(test-assert "native OS has hello"
  (member "hello" (map package-name (operating-system-packages os))))
(test-assert "server explains packages without a user"
  (positive? (vector-length (assq-ref (explain-report (machine-index host) "hello"
                                                      #:packages-only? #t) 'matches))))
(test-equal "server explains boot" (target os) (assq-ref (topic (machine-index host) "boot") 'targets))
(define-class <other> (<workstation>))
(define-method (machine-timezone (m <other>)) "America/New_York")
(define guest (user #:name "guest"))
(define desk (machine #:host "demo" #:class <other> #:users (list guest)
                      #:file-systems (machine-file-systems host)))
(define actual (machine->operating-system desk))
(define index (explanation-index guest desk))
(test-equal "workstation boot" (target actual) (assq-ref (topic index "boot") 'targets))
(test-equal "workstation timezone" (operating-system-timezone actual)
  (assq-ref (topic index "demo") 'timezone))
(define-component extra-picker <picker>
  (packages (c) '("hello"))
  (commands (c d)
    (cons (command #:name 'refresh-index #:scope 'home #:description "Refresh" #:command "hello")
          (next-method))))
(define (view sessions)
  (desktop (inherit default-desktop)
           (compositors (map (lambda (s)
                               (if (eq? s sway)
                                   (with-components s #:picker extra-picker #:editor vim)
                                   s))
                             sessions))))
(for-each
 (lambda (sessions)
   (let* ((d (view sessions)) (u (user #:name "guest" #:desktop d))
          (m (machine #:host "demo" #:users (list u)))
          (i (explanation-index u m)))
     (test-assert "Home command survives session reordering"
       (pair? (command-plan i "refresh-index" #f #f)))
     (test-assert "a site's operation is available in the menu"
       (find (lambda (row) (equal? (second row) "refresh-index"))
             ((@@ (dots tools commands) menu-rows) i "sway")))
     (test-equal "Sway uses Vim for files and EDITOR" "vim"
       (assoc-ref (desktop-environment (desktop-for-session d sway)) "EDITOR"))))
 (list (list niri sway) (list sway niri)))
(define-component echo-app <application>
  (packages (c) '("hello"))
  (commands (c d)
    (list (command #:name 'check-guix-publish #:description "Collision" #:command "hello"))))
(define worker (user #:name "guest" #:applications (list echo-app)))
(define collision (machine #:host "cache" #:class <guest> #:users (list worker)
                           #:applications (list (guix-publish))))
(test-error "ambiguous command rejected before Home build" #t
  (select-home (site collision)))
(define directions (plain-file "directions" "Use the site conventions."))
(define limited (agent qwen-code #:skills '() #:servers '()))
(define custom
  (user #:name "guest" #:desktop (desktop (inherit default-desktop) (instructions directions))
        #:agents (list claude-code limited) #:agent-tools (site-tools #:root (getcwd))))
(define tools (user-components custom (machine #:host "demo" #:users (list custom))))
(test-eq "site instructions survive an agent's tools opt-out" directions
         (agent-instructions limited tools))
(test-assert "editable source evaluation requires an explicit decision"
  (not (member "explain" (mcp-server-approved (car (agent-servers claude-code tools))))))
(define service-kind-for-session (service-type
   (name 'test-session) (extensions '()) (description "System contribution from a session.")))
(define-component integrated <desktop-environment>
  (packages (c) '())
  (system-services (c m) (list (service service-kind-for-session #t))))
(define (member-of-session name)
  (user #:name name #:desktop (desktop (session integrated))))
(define shared (machine #:host "test" #:class <guest>
                        #:users (map member-of-session '("first" "second"))))
(test-equal "two users share one session System service" 1
  (count (lambda (s) (eq? (service-kind s) service-kind-for-session)) (operating-system-user-services (machine->operating-system shared))))
(test-assert "session environment is separately addressable"
  (let* ((fn (module-ref (resolve-interface '(dots)) 'session-environment))
         (d (view (list niri sway))))
    (equal? "vim" (assoc-ref (fn d sway) "EDITOR"))))
(test-assert "a remap can be declared without a mode"
  (let* ((r (remap (name 'keys) (vendor "04d9") (product "fc5e")
                   (device "/dev/input/by-id/test") (keys '((1 . kp1)))))
         (u (user #:name "guest" #:remaps (list r)))
         (m (machine #:host "demo" #:users (list u))))
    (equal? "remap-keys" (cdr (command-plan (explanation-index u m) "start-remap" "keys" #f)))))
(test-assert "explicit discovery does not depend on module exports"
  (let ((fn (module-ref (resolve-interface '(dots component import)) 'discover-programs)))
    (null? (fn "examples/dots" '() #:catalog '()))))
(test-equal "guest boot target" #("/dev/vda") (target os))
(test-equal "workstation boot target" #("/boot/efi") (target actual))
(test-equal "site policy reaches the native OS" "America/New_York"
  (operating-system-timezone actual))
(for-each
 (lambda (system)
   (let ((kinds (map (compose service-type-name service-kind)
                     (operating-system-user-services system))))
     (for-each (lambda (kind)
                 (test-equal "one hardening service of each kind" 1
                   (count (lambda (k) (eq? k kind)) kinds)))
               '(firewall hardened-sysctl))))
 (list actual os))
(test-equal "class policy is visible" "drop"
  (assq-ref (topic (machine-index host) "networking") 'input-policy))
(test-assert "only the secondary session gets an environment overlay"
  (let ((files (session-files (view (list niri sway)))))
    (and (= 1 (length files))
         (string-contains (plain-file-content (cadar files)) "export EDITOR="))))
(test-assert "headless agents have no desktop record"
  (let ((u (user #:name "guest" #:agents (list qwen-code))))
    (home-components? (user-components u host))))
(define-component conflicting <desktop-environment>
  (packages (c) '())
  (system-services (c m) (list (service service-kind-for-session #f))))
(test-error "two sessions disagree about the same System service" #t
  (machine->operating-system
   (machine #:host "test" #:class <guest>
            #:users (list (member-of-session "first")
                          (user #:name "second" #:desktop (desktop (session conflicting)))))))
(test-equal "actual GOOPS dispatch order" '((<other>) (<machine>))
  (map (lambda (method) (map class-name (method-specializers method)))
       (method-chain machine-timezone desk)))
(test-assert "Home methods are discoverable"
  (string? (assq-ref (topic index "user-desktop") 'doc)))
(test-assert "the public API has one command vocabulary"
  (not (module-variable (resolve-interface '(dots)) 'intent)))
(test-error "unknown component clause" #t
  (macroexpand '(define-component broken <application> (intents (c home) '()))))
(define-class <media> (<guest>))
(define-method (machine-services (m <media>))
  (cons (service docker-service-type) (next-method)))
(define media-os
  (machine->operating-system
    (machine #:host "media" #:class <media>
             #:applications (list (jellyfin #:library "/srv/media")))))
(test-assert "a site method satisfies application dependencies before Guix folds services"
  (fold-services (operating-system-services media-os)))
(let* ((existing (oci-container-configuration (image "example/other:latest")
                                               (provision "other")))
       (runtime (service oci-service-type (oci-configuration (containers (list existing)))))
       (host (machine #:host "media" #:class <media> #:services (list runtime)
                      #:applications (list (jellyfin #:library "/srv/media"))))
       (services (operating-system-services (machine->operating-system host)))
       (oci (fold-services services #:target-type oci-service-type)))
  (test-equal "Jellyfin extends the site's OCI runtime" '("jellyfin" "other")
    (sort (map oci-container-configuration-provision
               (oci-configuration-containers (service-value oci))) string<?))
  (test-assert "the full service graph composes" (fold-services services)))
(test-assert "a hardened guest accepts a server application"
  (fold-services
   (operating-system-services
    (machine->operating-system
     (machine #:host "cache" #:class <guest>
              #:applications (list (guix-publish)))))))
(let ((sam (user #:name "sam" #:remaps
                 (list (remap (name 'keys) (vendor "0000") (product "0000")
                              (device "/dev/input/by-id/test") (keys '((1 . kp1)))))))
      (pat (user #:name "pat" #:config-files '(("foo" "does-not-exist")))))
  (for-each
    (lambda (accounts)
      (let ((inventory (site (machine #:host "demo" #:class <guest>
                                                     #:users accounts))))
        (test-assert "a System does not open personal files" (select-system inventory))
        (test-assert "Sam can build regardless of account order" (select-home inventory #:user "sam"))
        (test-error "Pat still gets the import error" #t (select-home inventory #:user "pat"))))
    (list (list sam pat) (list pat sam))))
(test-assert "a generated import follows a customized editor"
  (let* ((desk (desktop (inherit default-desktop) (editor (make <emacs> #:daemon? #t))))
         (owner (user #:name "guest" #:dots "examples/dots" #:programs (list emacs) #:desktop desk)))
    (user-services owner (machine #:host "demo" #:users (list owner)))))
(test-assert "public question documentation follows generic objects"
  (every (lambda (g) (string? (generic-documentation g)))
         (list user-desktop machine-services component-commands)))
(let* ((d (desktop (inherit default-desktop)
                   (session niri (with-components sway #:terminal wezterm))
                   (editor vim)))
       (u (user #:name "guest" #:desktop d))
       (m (machine #:host "demo" #:users (list u)))
       (index (explanation-index u m))
       (report ((@ (dots tools methods) component-report) (list m) "demo" "guest" "vim" #f)))
  (for-each
    (lambda (entry)
      (let* ((session (assq-ref entry 'session))
             (command (assq-ref (car (command-plan index "open-editor" #f session)) 'command)))
        (test-equal "editor report agrees with session invocation" command
          (assq-ref entry 'command))))
    (vector->list (assq-ref report 'open-editor))))
(let* ((server (machine #:host "cache" #:class <guest> #:firewall (list (allow-port 2222))
                        #:applications (list (guix-publish #:access '("192.0.2.0/24")))))
       (network (topic (machine-index server) "networking")))
  (test-equal "one ruleset includes explicit and application access"
    '(2222 8080) (map (lambda (rule) (assq-ref rule 'port))
                     (vector->list (assq-ref network 'rules)))))
(define-component local-tool <application>
  (packages (c) '("hello"))
  (system-services (c m) (list (service service-kind-for-session #t)))
  (commands (c context)
    (list (command #:name 'greet #:scope 'home #:description "Say hello." #:command "hello"))))
(let* ((a (user #:name "sam" #:applications (list local-tool)))
       (b (user #:name "pat" #:applications (list local-tool)))
       (host (machine #:class <guest> #:host "demo" #:users (list a b)))
       (os (machine->operating-system host)))
  (test-equal "a Home application's shared System requirement is supplied once" 1
    (count (lambda (s) (eq? (service-kind s) service-kind-for-session))
           (operating-system-user-services os))))
(let* ((desk (desktop (inherit default-desktop) (picker wofi)))
       (owner (user #:name "sam" #:desktop desk #:applications (list local-tool)))
       (host (machine #:host "demo" #:users (list owner)))
       (idx (explanation-index owner host))
       (rows ((@@ (dots tools commands) menu-rows) idx "niri")))
  (test-equal "Wofi uses the current Home command menu"
    "dots-home menu | wofi --dmenu | dots-home choose"
    (assq-ref (car (command-plan idx "pick-command" #f "niri")) 'command))
  (test-equal "a local application contributes one selectable row" 1
    (count (lambda (row) (equal? "greet" (second row))) rows))
  (test-assert "the picker does not list itself"
    (not (find (lambda (row) (equal? "pick-command" (second row))) rows))))
(define failures (test-runner-fail-count (test-runner-current)))
(test-end "contracts")
(exit (zero? failures))
