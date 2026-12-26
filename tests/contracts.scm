;;; Counterexamples from the review. Exercise public values and native Guix records.
(use-modules (dots) (dots tools inspect) (dots tools commands)
             (dots desktop) (dots desktop login) (dots component agent base)
             (gnu system) (gnu bootloader) (gnu services)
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
(define inherited (machine #:host "demo" #:class <other> #:system os #:users (list guest)))
(define actual (machine->operating-system inherited))
(define index (explanation-index guest inherited))
(test-equal "inherited boot" (target actual) (assq-ref (topic index "boot") 'targets))
(test-equal "inherited timezone" (operating-system-timezone actual)
  (assq-ref (topic index "demo") 'timezone))
(define-component extra-picker <picker>
  (packages (c) '("hello"))
  (commands (c d)
    (cons (command #:name 'refresh-index #:scope 'home #:description "Refresh" #:command "hello")
          (next-method))))
(define (view sessions)
  (desktop (inherit default-desktop) (compositors sessions) (editor emacs vim)
           (picker fuzzel extra-picker)
           (session-roles '((sway (picker . extra-picker) (editor . vim))))))
(for-each
 (lambda (sessions)
   (let* ((d (view sessions)) (u (user #:name "guest" #:desktop d))
          (m (machine #:host "demo" #:users (list u)))
          (i (explanation-index u m)))
     (test-assert "Home command survives session reordering"
       (pair? (command-plan i "refresh-index" #f #f)))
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
  (select-home (site #:machines (list collision))))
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
  (count (lambda (s) (eq? (service-kind s) service-kind-for-session)) (machine-services shared)))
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
(define native (guest-system #:host "native"))
(test-equal "native constructor supplies a real boot target" #("/dev/vda") (target native))
(test-assert "workstation supplies a native OS"
  (operating-system? (workstation-system #:host "desk" #:file-systems '())))
(test-assert "hardening adds services and preserves the target"
  (let ((secure (hardened native)))
    (and (equal? (target secure) (target native))
         (> (length (operating-system-user-services secure))
            (length (operating-system-user-services native))))))
(test-error "cannot duplicate hardening" #t (hardened (hardened native)))
(test-equal "inherited network is not guessed" "inherited (unverified)"
  (assq-ref (topic (machine-index (machine #:host "test" #:system native)) "networking") 'input-policy))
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
  (machine-services
   (machine #:host "test" #:class <guest>
            #:users (list (member-of-session "first")
                          (user #:name "second" #:desktop (desktop (session conflicting)))))))
(test-equal "actual GOOPS dispatch order" '(#("<other>") #("<machine>"))
  (method-chain machine-timezone inherited))
(test-assert "Home methods are discoverable"
  (string? (assq-ref (topic index "user-desktop") 'doc)))
(test-eq "old and new command declarations share one generic"
  component-intents component-commands)
(test-error "legacy spelling cannot replace a command declaration" #t
  (macroexpand '(define-component broken <application>
                  (commands (c home) '()) (intents (c home) '()))))
(define failures (test-runner-fail-count (test-runner-current)))
(test-end "contracts")
(exit (zero? failures))
