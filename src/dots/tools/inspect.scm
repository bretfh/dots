;;; A description of declarations, safe to read without loading a person's
;;; Scheme modules. Keep file targets and variable names, never their contents.
(define-module (dots tools inspect)
  #:use-module (dots build resolution)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (ice-9 format)
  #:use-module (oop goops)
  #:use-module (gnu bootloader)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module ((guix packages) #:select (package? package-name))
  #:use-module (guix gexp)
  #:use-module ((gnu packages guile) #:select (guile-json-4))
  #:use-module (dots component intent)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module ((dots component import) #:select (user-file-plans generated-outputs))
  #:use-module (dots tools methods)
  #:use-module ((dots tools commands) #:select (help-cards))
  #:use-module (dots site machine)
  #:use-module (dots desktop profile base)
  #:use-module (dots component shell base)
  #:use-module (dots desktop theme base)
  #:use-module (dots site user)
  #:export (package-label system-application-topic machine-index explanation-index explanation-service))

(define (label x) (format #f "~a" x))
(define (names xs) (list->vector (map label xs)))
(define (program c) (label (component-name c)))

(define (origin d key)
  (match (desktop-source d key)
    ((name file line)
     `((declaration . ,(and name (label name)))
       (file . ,file) (line . ,line)))
    (_ #f)))

(define (package-label p)
  (cond ((package? p) (package-name p))
        ((string? p) p)
        ((pair? p)
         (let ((base (package-label (car p))))
           (and base (if (or (null? (cdr p)) (equal? (cadr p) "out"))
                         base (string-append base ":" (cadr p))))))
        (else #f)))

;; A service can install a program directly into the home profile. Keep
;; this edge, e.g. emacs -> home-emacs-config -> emacs-pgtk.
(define (service-packages s)
  (append-map
   (lambda (ext)
     (if (eq? (service-extension-target ext) home-profile-service-type)
         ((service-extension-compute ext) (service-value s))
         '()))
   (service-type-extensions (service-kind s))))

(define (paths prefix files)
  (map (lambda (entry) (string-append prefix (car entry))) files))

(define (uses d role)
  (list->vector
   (append-map
    (lambda (c)
      (filter-map
       (match-lambda
         ((key where command)
          (and (eq? role key) command
               `((program . ,(program c)) (location . ,where)
                 (command . ,command)
                 (alternative . ,(not (memq c (desktop-active d))))))))
       (component-uses c (if (is-a? c <session>) (desktop-for-session d c) d))))
    (desktop-all d))))

(define (program-fields d role c primary? sessions)
  (let* ((install (resolve component-install-services c d))
         (run (if (memq c (desktop-active d)) (resolve component-services c d) '()))
         (session (desktop-compositor d))
         (login (and (eq? role 'compositor) (pair? sessions)
                     (resolve component-session c d))))
    `((description . ,(component-description c))
      (implementation . ,(label (component-implementation c)))
      (launch . ,(if (eq? role 'editor)
                     (open-editor c (desktop-terminal d))
                     (component-launch c)))
      (provides . ,(names (component-provides c)))
      (login-package . ,(and login (member login sessions) (package-label login)))
      (command . ,(component-command c))
      (variables . ,(if primary? (names (map car (component-environment c))) #()))
      (startup . ,(and primary? session (session-start session c d)))
      (services . ,(names (map (compose service-type-name service-kind) run)))
      (install . ,(names (map (compose service-type-name service-kind) install)))
      (packages . ,(names (delete-duplicates
                           (filter-map package-label
                            (append (resolve component-packages c)
                                    (component-service-inputs c)
                                    (append-map service-packages (append install run)))))))
      (outputs . ,(names (map (match-lambda
                                  ((path name method)
                                   (format #f "~a ~a -> ~~/~a" name method path)))
                                (generated-outputs c d))))
      (files . ,(names (append (paths "~/.config/" (resolve component-config-files c d))
                               (paths "~/" (resolve component-home-files c d))
                               (paths "/etc/" (resolve component-etc-files c d)))))
      (classes . ,(lineage c)))))

(define (shortcut-topics d)
  (append-map
   (lambda (session)
     (let ((context (desktop-for-session d session)))
       (map (match-lambda
              ((chord action)
               (let* ((use (find (lambda (a) (and (third a) (equal? chord (second a))))
                                 (component-uses session context)))
                      (role (and use (car use))))
                 `((kind . "shortcut") (name . ,chord)
                   (program . ,(program session)) (action . ,action)
                   (opens . ,(and role (label role)))
                   (source . ,(origin d (if role (second (assq role desktop-role-specs))
                                              'compositors)))))))
            (component-bindings session context))))
   (desktop-compositors d)))

(define (intent-topic provider i source session xdg bindings)
  ;; A built-in action can exist without an external entry point.
  `((kind . "intent") (name . ,(label (intent-name i)))
    (provider . ,(program provider)) (source . ,source)
    (invocation . ,(cond ((intent-native? i) "native-only")
                         ((intent-unavailable i) "unavailable")
                         (else "shell")))
    (program . ,session) (xdg . ,xdg)
    (description . ,(intent-description i))
    (requires . ,(names (intent-requires i))) (file . ,(intent-file? i))
    (unavailable . ,(intent-unavailable i)) (command . ,(intent-command i))
    (bindings . ,(names bindings))))

(define (intent-topics d)
  (append-map
   (lambda (s)
     (let* ((view (if s (desktop-for-session d s) d))
            (bindings (if s (component-uses s view) '())))
       (map
        (match-lambda
          ((provider . i)
           (let* ((role (find (lambda (entry) (eq? (cdr entry) provider))
                              (desktop-providers view)))
                  (field (if role (second (assq (car role) desktop-role-specs))
                             'applications))
                  (command (intent-command i)))
             (intent-topic provider i
               (origin d field) (and s (program s)) (and s (component-xdg-name s))
               (filter-map
                (match-lambda
                  ((key location action)
                   (and role (eq? (car role) key)
                        command (equal? command action) location)))
                bindings)))))
        (desktop-intents view))))
   (if (desktop-session d) (desktop-compositors d) '(#f))))

(define (desktop-topics d sessions)
  (define roles (desktop-named-roles d))
  (define role-topics
    (match-lambda
      ((role field class doc)
       (let* ((items (assq-ref roles field))
              (first (desktop-provider d role))
              (native? (and first (not (memq first items))))
              (placeholder? (or native? (not first)))
              (built-in (filter-map
                         (lambda (s) (and (memq role (component-provides s)) (program s)))
                         (desktop-compositors d))))
         (map (lambda (c)
                (let ((primary? (or (eq? c first) (and native? (not c)))))
                  `((kind . "program") (name . ,(and c (program c)))
                    (role . ,(label role)) (plural . ,(label field))
                    (summary . ,doc)
                    (source . ,(origin d (if (and native? primary?) 'compositors field)))
                    (built-in . ,(names built-in))
                    (providers . ,(list->vector
                                   (map (lambda (s)
                                          `((session . ,(program s))
                                            (provider . ,(and=> (desktop-provider d role #:session s)
                                                               program))))
                                        (desktop-compositors d))))
                    (selected . ,(and first (program first)))
                    (alternatives . ,(names (map program (delq first items))))
                    (uses . ,(if (and primary? c) (uses d role) #()))
                    ,@(if c (program-fields d role c primary? sessions) '()))))
              (if placeholder? (cons #f items) items))))))
  (append
   (append-map role-topics desktop-role-specs)
   (map (lambda (c)
          `((kind . "application") (name . ,(program c))
            (source . ,(origin d 'applications))
            ,@(program-fields d 'application c #t sessions)))
        (desktop-applications d))
   (if (null? (desktop-models d)) '()
       (list `((kind . "models") (name . "models")
               (source . ,(origin d 'models)) (packages . #("llama-cpp")))))
   (intent-topics d)
   (shortcut-topics d)
   (if (not (desktop-theme d)) '()
       (list `((kind . "theme") (name . ,(label (theme-name (desktop-theme d))))
           (source . ,(origin d 'theme))
           (alternatives . ,(names (map theme-name (desktop-themes d)))))))
   (map (lambda (p)
          `((kind . "profile") (source . ,(origin d 'profiles))
            ,@(profile-report p d)
            (sessions . ,(list->vector
                          (map (lambda (s)
                                 `((session . ,(program s))
                                   ,@(profile-report p (desktop-for-session d s))))
                               (desktop-compositors d))))))
        (desktop-profiles d))))

;; Restrict class lookup to the objects selected for this user and host.
(define (class-descriptions instances)
  (list->vector
   (map (lambda (class)
          `((kind . "class") (name . ,(label (class-name class)))
            (parents . ,(names (map class-name (class-direct-supers class))))
            (methods . ,(names
                         (sort (delete-duplicates
                                (map (compose label generic-function-name method-generic-function)
                                     (class-direct-methods class))) string<?)))))
        (delete-duplicates
         (append-map (lambda (x)
                       (take-while (lambda (c) (not (memq c (list <object> <top>))))
                                   (class-precedence-list (class-of x))))
                     instances)))))

(define (specializers generic m)
  (map (compose class-name car method-specializers)
       (or (compute-applicable-methods generic (list m)) '())))

(define (boot-topic m)
  ;; A home-only machine may have no bootloader method.
  (let* ((methods (specializers machine-bootloader m))
         (config (and (pair? methods) (machine-bootloader m))))
    `((kind . "boot") (name . "boot")
      (kernel . ,(package-label (machine-kernel m)))
      (kernel-methods . ,(names (specializers machine-kernel m)))
      (bootloader . ,(and config (label (bootloader-name
                                        (bootloader-configuration-bootloader config)))))
      (targets . ,(if config (names (bootloader-configuration-targets config)) #())))))

(define (import-topic plan)
  (match plan
    ((name packages rows)
     `((kind . "import") (name . ,(label name))
       (packages . ,(names (filter-map package-label packages)))
       (files . ,(names (paths "~/.config/" rows)))
       (inputs . ,(names (map (match-lambda
                               ((target source)
                                (string-append source " -> ~/.config/" target)))
                             rows)))))))

(define (package-topics u m choices)
  (define* (listed key #:optional (target "Home"))
    (append-map (lambda (t)
                  (if (equal? target (or (assq-ref t 'target) "Home"))
                      (vector->list (or (assq-ref t key) #())) '()))
                choices))
  (define (topic kind target name packages)
    `((kind . ,kind) (target . ,target) (name . ,(label name))
      (packages . ,(names (delete-duplicates packages)))))
  (define (direct target groups packages known)
    (let* ((all (filter-map package-label packages))
           (grouped (filter-map
                     (lambda (g)
                       (let ((members (lset-intersection equal? (filter-map package-label (cdr g)) all)))
                         (and (pair? members) (topic "group" target (car g) members))))
                     groups))
           (extra (lset-difference equal? all known
                                   (filter-map package-label (append-map cdr groups)))))
      (if (null? extra) grouped
          (cons (topic "packages" target
                       (if (equal? target "Home") "user-packages" "machine-packages")
                       extra) grouped))))
  (define covered (append (listed 'install) (listed 'services)))
  (append
   (direct "Home" (resolve user-package-groups u m) (resolve user-packages u m) (listed 'packages))
   (direct "System" (resolve machine-package-groups m) (resolve machine-packages m)
           (append (listed 'packages "System")
                   (filter-map (lambda (t) (assq-ref t 'login-package)) choices)))
   (filter-map
    (lambda (s)
      (let ((name (label (service-type-name (service-kind s)))))
        (and (not (member name covered))
             (let ((packages (filter-map package-label (service-packages s))))
               (and (pair? packages) (topic "service" "Home" name packages))))))
    (resolve user-services u m))))

(define* (system-application-topic app m #:optional (operations (component-intents app m)))
  "Describe APP as it would run on machine M."
  (let ((services (resolve component-system-services app m)))
    `((kind . "application") (target . "System")
      (name . ,(program app)) (description . ,(component-description app))
      (packages . ,(names (filter-map package-label (component-packages app))))
      (operations . ,(names (map intent-name operations)))
      (access . ,(names (component-access app)))
      (services . ,(names (map service-type-name
                               (append (component-system-dependencies app)
                                       (map service-kind services))))))))

(define (system-topics m)
  ;; Validate the same listeners and source networks used by the OS builder.
  (resolve application-endpoints m)
  (append-map
   (lambda (app)
     (let ((operations (component-intents app m)))
       (cons (system-application-topic app m operations)
             (map (lambda (i) (intent-topic app i #f "system" #f '())) operations))))
   (resolve machine-applications m)))

(define (network-topic m)
  (define (rule proto port from interface)
    `((protocol . ,(label proto)) (port . ,port)
      (from . ,(names from)) (interface . ,interface)))
  `((kind . "networking") (name . "networking")
    (firewall-methods . ,(names (specializers machine-firewall m)))
    (rules . ,(list->vector
               (append
                (map (lambda (entry) (apply rule entry)) (resolve machine-firewall m))
                (filter-map
                 (match-lambda
                   ((host port from) (and (pair? from) (rule 'tcp port from #f))))
                 (resolve application-endpoints m)))))))

(define (machine-index m)
  "Inspect a server without requiring a Home user."
  `((host . ,(machine-host-name m)) (user . "system")
    (home . #f) (questions . #()) (classes . #())
    (topics . ,(list->vector (cons (network-topic m) (system-topics m))))))

(define (explanation-index u m)
  "Describe the choices made for user U on machine M."
  (with-resolution
    (let* ((d (resolve user-components u m))
           ;; Window help looks up a program by its app ID. An imported file
           ;; with the same name remains a separate, secondary result.
           (choices (append (system-topics m) (if d (desktop-topics d (resolve machine-session-packages m)) '())
                            (map import-topic (resolve user-file-plans u m)))))
      `((user . ,(user-name u)) (host . ,(machine-host-name m))
        (home . ,(resolve user-home-directory u m))
        (topics . ,(list->vector
                    (append
                     `(((kind . "machine") (name . ,(machine-host-name m))
                        (classes . ,(lineage m)) (locale . ,(machine-locale m))
                        (timezone . ,(machine-timezone m)))
                       ((kind . "account") (name . ,(user-name u))
                        (classes . ,(lineage u)) (groups . ,(names (resolve user-groups u m)))
                        (shells . ,(names (map shell-name (resolve user-shells u m)))))
                       ,@(if (and (pair? (specializers machine-bootloader m))
                                  (machine-bootloader m))
                             (list (boot-topic m)) '())
                       ,(network-topic m))
                     choices (package-topics u m choices))))
        (classes . ,(class-descriptions (cons* m u (if d (desktop-all d) '()))))
        (questions . ,(generic-report #f))))))

(define* (explanation-service u m #:key (command "dots"))
  "Ship a read-only index with its own reader in this home generation."
  (let* ((index (explanation-index u m))
         (data (plain-file "dots-index.scm" (object->string index)))
         (cards (plain-file "help.sexp" (object->string (help-cards index))))
         (reader
          (program-file
           "dots"
           (with-extensions (list guile-json-4)
             (with-imported-modules '((dots tools commands))
               #~(begin
                   (use-modules (dots tools commands))
                   (exit (run-dots (call-with-input-file #$data read)
                                   (cdr (command-line)) "home"))))))))
    (simple-service 'dots-explain home-files-service-type
                    `((,(string-append ".local/bin/" command) ,reader)
                      (".local/share/dots/help.sexp" ,cards)))))
