;;; Run with guix repl -L src tests/introspection.scm
(use-modules (dots) (dots tools inspect) (dots tools commands)
             (ice-9 documentation) (oop goops) (srfi srfi-1) (srfi srfi-64))

(test-begin "introspection")
(define runner (test-runner-current))
(define-class <test-machine> (<machine>))
(define-method (user-desktop (u <user>) (m <test-machine>))
  "Choose a desktop for the test machine."
  (next-method))
(define-component helper <application>
  (packages (c) '())
  (commands (c d)
    (list (command #:name 'demo #:description "Test operation." #:scope 'home #:command "true"))))
(define keys
  (remap (name 'keys) (vendor "0000") (product "0000")
         (device "/dev/input/by-id/test") (keys '((1 . kp1)))))
(define-desktop desk
  (inherit default-desktop)
  (session niri (with-components sway #:picker wofi))
  (bindings (list (key-binding "Mod+G" 'demo)))
  (modes (list (mode (name 'work) (remaps (list keys))))))
(define owner (user #:name "guest" #:desktop desk #:applications (list helper)))
(define host (machine #:host "demo" #:class <test-machine> #:users (list owner)))
(define methods (method-chain user-desktop owner host))
(test-eq "discovery returns the actual generic" user-desktop
  (assq-ref (question-generics) 'user-desktop))
(test-equal "site dispatch specializes the second argument"
  '((<user> <test-machine>) (<user> <top>))
  (map (lambda (m) (map class-name (method-specializers m))) methods))
(test-equal "next-method preserves method documentation"
  "Choose a desktop for the test machine." (method-documentation (car methods)))
(test-equal "the contract still comes from the general method"
  (method-documentation (second methods)) (generic-documentation user-desktop))
(test-assert "Guile ,describe sees all contracts"
  (every (lambda (p)
           (let ((doc (object-documentation (cdr p))))
             (and (string? doc) (equal? doc (generic-documentation (cdr p))))))
         (question-generics)))
(test-assert "no JSON report in the site language"
  (not (module-variable (resolve-interface '(dots)) 'generic-report)))
(define index (explanation-index owner host))
(define (plan session) (command-plan index "start-remap" "keys" session))
(test-assert "session-bound remaps reject absent, unknown and ambiguous sessions"
  (every (lambda (s) (string? (plan s))) '(#f "unknown" "sway:niri")))
(test-equal "a shared remap uses the mode controller"
  '("session" "dots-mode" "dots-mode enable" "remap/keys")
  (let ((p (plan "foo:SWAY")))
    (append (map (lambda (key) (assq-ref (car p) key)) '(scope provider command))
            (list (cdr p)))))
(test-equal "local provider lookup works by program name" "picker"
  (assq-ref (vector-ref (assq-ref (explain-report index "wofi") 'matches) 0) 'role))
(test-equal "a session-local picker owns just its own shortcuts" '("sway")
  (let ((entry (vector-ref (assq-ref (explain-report index "wofi") 'matches) 0)))
    (delete-duplicates
     (map (lambda (use) (assq-ref use 'program)) (vector->list (assq-ref entry 'uses))))))
(test-equal "additional applications expose a single Home operation" "helper"
  (assq-ref (car (command-plan index "demo" #f #f)) 'provider))
(test-equal "a Home operation lists every managed binding without duplicating the command"
  #("Mod+G" "Mod4+G")
  (assq-ref (car (command-plan index "demo" #f #f)) 'bindings))
(for-each
 (lambda (chord)
   (let ((entry (vector-ref (assq-ref (explain-report index chord) 'matches) 0)))
     (test-equal chord '("demo" "desk")
       (list (assq-ref entry 'operation)
             (assq-ref (assq-ref entry 'source) 'declaration)))))
 '("Mod+G" "Mod4+G"))
(define (bound-index binding)
  (let* ((d (desktop (inherit desk) (bindings (list binding))))
         (u (user #:name "guest" #:desktop d #:applications (list helper))))
    (explanation-index u (machine #:host "demo" #:users (list u)))))
(test-error "shortcut refers to a missing command" #t
  (bound-index (key-binding "Mod+G" 'missing)))
(test-error "shortcut passes a value to a zero-argument command" #t
  (bound-index (key-binding "Mod+G" 'demo "unexpected")))
(test-error "shortcut refers to an undeclared remap" #t
  (bound-index (key-binding "Mod+G" 'start-remap "absent")))
(test-assert "declared shortcut argument passes the runtime planner"
  (bound-index (key-binding "Mod+G" 'start-remap "keys")))
(test-end "introspection")
(exit (zero? (test-runner-fail-count runner)))
