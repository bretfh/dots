;;; A description of declarations, safe to read without loading a person's
;;; Scheme modules. Keep file targets and variable names, never their contents.
(define-module (dots tools inspect)
  #:use-module (dots build resolution)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (ice-9 format)
  #:use-module (oop goops)
  #:use-module (gnu bootloader)
  #:use-module (gnu system)
  #:use-module (gnu home)
  #:use-module (gnu services)
  #:use-module ((dots site services hardening) #:select (firewall-service-type))
  #:use-module (gnu home services)
  #:use-module ((guix packages) #:select (package? package-name))
  #:use-module (guix gexp)
  #:use-module ((gnu packages guile) #:select (guile-json-4))
  #:use-module (dots command)
  #:use-module (dots component agent base)
  #:use-module (dots component agent models)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module ((dots component import) #:select (user-file-plans generated-outputs))
  #:use-module (dots tools methods)
  #:use-module ((dots tools commands) #:select (help-cards command-plan))
  #:use-module (dots site machine)
  #:use-module (dots desktop mode base)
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

(define (selection-source d role provider)
  "Explain a local override before falling back to the list of installed programs."
  (let* ((session (desktop-session d))
         (local (and session (session-components session))))
    (or (and role local (assq role local) (origin d 'compositors))
        (and provider (origin d provider))
        (origin d (if role (second (assq role desktop-role-specs)) 'applications)))))

(define (resource-topics d)
  ;; Only identify endpoints and ownership. Never copy an MCP environment,
  ;; command line or the contents of a skill into the inspection snapshot.
  (define (clients item selected)
    (names (filter-map (lambda (a) (and (memq item (selected a d)) (program a)))
                       (desktop-agents d))))
  (define (resource kind field item name contribution selected)
    (let* ((owner (find (lambda (c)
                          (member (name item) (map name (resolve contribution c))))
                        (desktop-all d)))
           (role (and owner (find (lambda (entry) (memq owner (cdr entry)))
                                  (desktop-named-roles d)))))
      `((kind . ,kind) (name . ,(name item))
        (provider . ,(and owner (program owner)))
        (source . ,(or (origin d item) (and owner (origin d owner))
                       (origin d (cond (role (car role)) (owner 'applications) (else field)))))
        (agents . ,(clients item selected)))))
  (append
   (map (lambda (s) (resource "mcp-server" 'mcp-servers s mcp-server-name component-servers agent-servers))
        (desktop-mcp-servers d))
   (map (lambda (s) (resource "skill" 'skills s skill-name component-skills agent-skills))
        (desktop-skills d))
   (map (lambda (m)
          `((kind . "model") (name . ,(model-name m))
            (description . ,(model-description m))
            (endpoint . ,(model-base-url m))
            (source . ,(or (origin d m) (origin d 'models)))
            (services . ,(vector (string-append "model-" (model-name m))))
            (agents . ,(clients m agent-models))))
        (desktop-models d))))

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

(define (uses d role provider)
  (list->vector
   (append-map
    (lambda (c)
      (let ((view (if (is-a? c <session>) (desktop-for-session d c) d)))
        (if (not (eq? provider (desktop-provider view role))) '()
            (filter-map
             (match-lambda
               ((key where command . _)
                (and (eq? role key) command
                     `((program . ,(program c)) (location . ,where)
                       (command . ,command)
                       (alternative . ,(not (memq c (desktop-active d))))))))
             (component-uses c view)))))
    (desktop-all d))))

(define (program-fields d role c primary? sessions)
  (let* ((install (resolve component-install-services c d))
         (run (if (memq c (desktop-active d)) (resolve component-services c d) '()))
         (session (desktop-compositor d))
         (login (and (eq? role 'compositor) (pair? sessions)
                     (resolve component-session c d))))
    `((description . ,(component-description c))
      (implementation . ,(label (component-implementation c)))
      ,@(if (eq? role 'editor)
            `((launches . ,(list->vector
                            (map (lambda (s)
                                   (let ((view (desktop-for-session d s)))
                                     `((session . ,(program s))
                                       (launch . ,(open-editor c (desktop-external view 'terminal))))))
                                 (desktop-compositors d)))))
            `((launch . ,(component-launch c))))
      (provides . ,(names (component-provides c)))
      (login-package . ,(and login (member (package-label login) (map package-label sessions)) (package-label login)))
      (command . ,(component-command c))
      (variables . ,(if primary? (names (map car (component-environment c))) #()))
      (startup . ,(and session (memq c (desktop-primaries d)) (session-start session c d)))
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
     (let* ((context (desktop-for-session d session))
            (actions (component-uses session context)))
       (map (match-lambda
              ((chord action)
               (let* ((use (find (lambda (a) (and (third a) (equal? chord (second a))))
                                 actions))
                      (role (and use (car use))))
                 `((kind . "shortcut") (name . ,chord)
                   (program . ,(program session)) (action . ,action)
                   (opens . ,(and role (label role)))
                   (operation . ,(and use (pair? (cdddr use)) (label (fourth use))))
                   (source . ,(cond (role (selection-source context role (desktop-provider context role)))
                                    (use (origin d 'bindings))
                                    (else (origin d 'compositors))))))))
            (component-bindings session context))))
   (desktop-compositors d)))

(define (command-topic provider i source session xdg bindings)
  ;; Preserve the original wire tag for installed help readers.
  ;; A built-in action can exist without an external entry point.
  `((kind . "command") (name . ,(label (command-name i)))
    (provider . ,(if (string? provider) provider (program provider))) (source . ,source)
    (invocation . ,(cond ((command-native? i) "native-only")
                         ((command-unavailable i) "unavailable")
                         (else "shell")))
    (scope . ,(cond (xdg "session") ((equal? session "system") "system") (else "home")))
    (program . ,session) (xdg . ,xdg)
    (description . ,(command-description i))
    (argument . ,(and=> (command-argument i) label))
    (choices . ,(names (command-choices i))) (prefix . ,(command-prefix i))
    (requires . ,(names (command-requires i))) (file . ,(command-file? i))
    (unavailable . ,(command-unavailable i)) (command . ,(command-invocation i))
    (bindings . ,(names bindings))))

(define (command-topics d remaps)
  ;; The same user remap can run directly under Shepherd or share a mode's
  ;; state and session selection. Follow its command scope in both cases.
  (define requests (remap-commands d remaps))
  (define sessions (if (and d (desktop-session d)) (desktop-compositors d) '(#f)))
  (define (session-bindings session)
    (if session (component-uses session (desktop-for-session d session)) '()))
  (define bindings (map session-bindings sessions))
  ;; A Home command has one entry even when different sessions bind it.
  (define home-bindings (concatenate bindings))
  (define (for-session session shortcuts)
    (let* ((view (if session (desktop-for-session d session) d))
           (providers (if d (desktop-providers view) '())))
      (map
       (match-lambda
         ((provider . i)
          (let* ((s (and (eq? (command-scope i) 'session) session))
                 (role (find (lambda (entry) (eq? (cdr entry) provider)) providers))
                 (source (cond ((equal? provider "dots-mode") (origin d 'modes))
                               ((string? provider) #f)
                               ((eq? 'local-models (component-name provider)) (origin d 'models))
                               (else (selection-source view (and role (car role)) provider)))))
            (command-topic provider i source (and s (program s))
                           (and s (component-xdg-name s))
                           (delete-duplicates
                            (filter-map
                             (match-lambda
                               ((key location action name . _)
                                (and action (eq? (command-name i) name)
                                     (or (not key) (eq? provider (assq-ref providers key)))
                                     location))
                               (_ #f))
                             (if s shortcuts home-bindings)))))))
       (append (map (lambda (i)
                      (cons (if (eq? (command-scope i) 'home) "shepherd" "dots-mode") i))
                    requests)
               (if d (map (lambda (i) (cons "dots-mode" i)) (mode-commands view)) '())
               (if d (desktop-commands view) '())))))
  (delete-duplicates (append-map for-session sessions bindings)))

(define (check-commands d topics)
  "Only distinct graphical sessions can overload a name. Validate each custom
shortcut against exactly the command and argument table the Home will run."
  (let ((seen '()))
    (for-each
     (lambda (topic)
       (when (equal? "command" (assq-ref topic 'kind))
         (let ((name (assq-ref topic 'name)) (session (assq-ref topic 'xdg)))
           (when (any (lambda (entry)
                        (and (equal? name (car entry))
                             (or (not session) (not (cdr entry))
                                 (string-ci=? session (cdr entry)))))
                      seen)
             (error "ambiguous command" name session))
           (set! seen (acons name session seen)))))
     topics))
  (when (and (desktop? d) (pair? (desktop-bindings d)))
    (let ((index `((topics . ,(list->vector topics)))))
      (for-each
       (lambda (session)
         (let ((xdg (component-xdg-name session)))
           (for-each
            (match-lambda
              ((#f chord _ name value)
               (let ((result (command-plan index (label name) value xdg)))
                 (when (string? result)
                   (error "invalid key binding" xdg chord name value result))))
              (_ #f))
            (component-uses session (desktop-for-session d session)))))
       (desktop-compositors d))))
  topics)

(define (desktop-topics d sessions)
  (define roles (installed-roles d))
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
                    (source . ,(cond ((and native? primary?) (origin d 'compositors))
                                     (primary? (selection-source d role c))
                                     ((memq c (assq-ref (desktop-named-roles d) field))
                                      (or (origin d c) (origin d field)))
                                     (else (origin d 'compositors))))
                    ,@(if (and c (eq? role 'agent)) (agent-fields c d) '())
                    (built-in . ,(names built-in))
                    (providers . ,(list->vector
                                   (map (lambda (s)
                                          `((session . ,(program s))
                                            (provider . ,(and=> (desktop-provider d role #:session s)
                                                               program))))
                                        (desktop-compositors d))))
                    (selected . ,(and first (program first)))
                    (alternatives . ,(names (map program (delq first items))))
                    (uses . ,(if c (uses d role c) #()))
                    ,@(if c (program-fields d role c primary? sessions) '()))))
              (if placeholder? (cons #f items) items))))))
  (append
   (append-map role-topics
               (if (desktop? d) desktop-role-specs
                   (if (pair? (desktop-agents d)) (list (assq 'agent desktop-role-specs)) '())))
   (map (lambda (c)
          `((kind . "application") (name . ,(program c))
            (source . ,(or (origin d c) (origin d 'applications)))
            (uses . #())
            ,@(program-fields d 'application c (memq c (desktop-primaries d)) sessions)))
        (desktop-applications d))
   (resource-topics d)
   (map (lambda (c)
          `((kind . "models") (name . "models")
            (models . ,(names (map model-name (desktop-models d))))
            (source . ,(origin d 'models))
            ,@(program-fields d 'application c (memq c (desktop-primaries d)) sessions)))
        (desktop-model-components d))
   (shortcut-topics d)
   (if (not (and (desktop? d) (desktop-theme d))) '()
       (list `((kind . "theme") (name . ,(label (theme-name (desktop-theme d))))
           (source . ,(origin d 'theme))
           (alternatives . ,(names (map theme-name (desktop-themes d)))))))
   (map (lambda (p)
          `((kind . "mode") (source . ,(origin d 'modes))
            ,@(mode-report p d)
            (sessions . ,(list->vector
                          (map (lambda (s)
                                 `((session . ,(program s))
                                   ,@(mode-report p (desktop-for-session d s))))
                               (desktop-compositors d))))))
        (desktop-modes d))))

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
  (map (compose class-name car method-specializers) (method-chain generic m)))

(define (boot-topic os)
  (let ((config (operating-system-bootloader os)))
    `((kind . "boot") (name . "boot")
      (kernel . ,(package-label (operating-system-kernel os)))
      (bootloader . ,(label (bootloader-name (bootloader-configuration-bootloader config))))
      (targets . ,(names (bootloader-configuration-targets config))))))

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

(define (package-topics u m choices os home)
  (define* (listed key #:optional (target "Home"))
    (append-map (lambda (t)
                  (if (equal? target (or (assq-ref t 'target) "Home"))
                      (vector->list (or (assq-ref t key) #())) '()))
                choices))
  (define (topic kind target name packages)
    `((kind . ,kind) (target . ,target) (name . ,(label name))
      (packages . ,(names (delete-duplicates packages)))))
  (define (direct target requests packages known)
    (let* ((groups (map (lambda (g) (cons (car g) (resolve-packages (cdr g)))) requests))
           (all (filter-map package-label packages))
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
   (if home (direct "Home" (resolve user-package-groups u m)
                    (home-environment-packages home) (listed 'packages)) '())
   (if os (direct "System" (resolve machine-package-groups m) (operating-system-packages os)
                  (append (listed 'packages "System")
                          (filter-map (lambda (t) (assq-ref t 'login-package)) choices))) '())
   (filter-map
    (lambda (s)
      (let ((name (label (service-type-name (service-kind s)))))
        (and (not (member name covered))
             (let ((packages (filter-map package-label (service-packages s))))
               (and (pair? packages) (topic "service" "Home" name packages))))))
    (if home (home-environment-user-services home) '()))))

(define* (system-application-topic app m #:optional (operations (component-commands app m)))
  "Describe APP as it would run on machine M."
  (let ((services (resolve component-system-services app m)))
    `((kind . "application") (target . "System")
      (name . ,(program app)) (description . ,(component-description app))
      (packages . ,(names (filter-map package-label (component-packages app))))
      (operations . ,(names (map command-name operations)))
      (access . ,(names (component-access app)))
      (services . ,(names (map service-type-name
                               (append (component-system-dependencies app)
                                       (map service-kind services))))))))

(define (system-topics m)
  ;; Validate the same listeners and source networks used by the OS builder.
  (resolve application-endpoints m)
  (append-map
   (lambda (app)
     (let ((operations (component-commands app m)))
       (cons (system-application-topic app m operations)
             (map (lambda (i) (command-topic app i #f "system" #f '())) operations))))
   (resolve machine-applications m)))

(define (network-topic m os)
  (define firewall
    (and os (find (lambda (s) (eq? (service-kind s) firewall-service-type))
                  (operating-system-user-services os))))
  (define policy (and firewall (service-value firewall)))
  (define (rule proto port from interface)
    `((protocol . ,(label proto)) (port . ,port)
      (from . ,(names from)) (interface . ,interface)))
  `((kind . "networking") (name . "networking")
    (input-policy . ,(and policy (car policy) "drop"))
    (firewall-methods . ,(names (specializers machine-firewall m)))
    (rules . ,(list->vector
               (append
                (map (lambda (entry) (apply rule entry)) (or (and policy (car policy)) '()))
                (filter-map
                 (match-lambda
                   ((host port from) (and (pair? from) (rule 'tcp port from #f))))
                 (if policy (second policy) '())))))))

(define (target-index m u)
  ;; Inspect the native values. A Home-only declaration has no implied OS.
  (with-resolution
    (let* ((os (and (not (home-only? m)) (resolve machine->operating-system m)))
           (home (and u (resolve machine-home m u)))
           (d (and u (resolve user-components u m)))
           (choices (check-commands d
                     (append (system-topics m)
                            (if u (command-topics d (user-remaps u)) '())
                            (if d (desktop-topics d (resolve machine-session-packages m)) '())
                            (if u (map import-topic (resolve user-file-plans u m)) '()))))
           (machine `((kind . "machine") (name . ,(machine-host-name m))
                      (classes . ,(lineage m))
                      (locale . ,(and os (operating-system-locale os)))
                      (timezone . ,(and os (operating-system-timezone os)))
                      (system-services . ,(names (if os (map (compose service-type-name service-kind)
                                                     (operating-system-user-services os)) '())))))
           (account (and u `((kind . "account") (name . ,(user-name u))
                             (classes . ,(lineage u)) (groups . ,(names (resolve user-groups u m)))
                             (shells . ,(names (map shell-name (resolve user-shells u m))))))))
      `((user . ,(if u (user-name u) "system")) (host . ,(machine-host-name m))
        (home . ,(and u (resolve user-home-directory u m)))
        (topics . ,(list->vector
                    (append (filter identity (list machine account (and os (boot-topic os))
                                                   (network-topic m os)))
                            choices (package-topics u m choices os home))))
        (classes . ,(class-descriptions
                    (append (list m) (resolve machine-applications m)
                            (if u (list u) '()) (if d (desktop-all d) '()))))
        (questions . ,(generic-report #f))))))

(define (machine-index m)
  "Inspect M, including machines without a Home."
  (target-index m #f))

(define (explanation-index u m)
  "Describe the choices made for user U on machine M."
  (target-index m u))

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
                      (".local/share/dots/index.scm" ,data)
                      (".local/share/dots/help.sexp" ,cards)))))
