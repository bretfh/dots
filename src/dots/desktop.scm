(define-module (dots desktop)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (guix records)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (ice-9 regex)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots command)
  #:use-module (dots component agent base)
  #:use-module (dots component agent models)
  #:use-module (dots component)
  #:use-module (dots home)
  #:re-export (home-components)
  #:use-module (dots site input)
  #:use-module (dots desktop theme ef-dream)
  #:export (desktop desktop? desktop-with-theme compose-home extend-home session-environment define-desktop desktop-role-specs desktop-source
            desktop-named-roles installed-roles desktop-roles desktop-all desktop-primaries desktop-active
            desktop-session desktop-provider desktop-providers desktop-external with-components session-component
            desktop-command-providers picker-command desktop-picker-launch
            desktop-model-components desktop-alternatives desktop-for-session desktop-editor-launch
            session-start open-editor terminal-exec desktop-terminal-exec
            desktop-mcp-servers desktop-skills desktop-instructions desktop-applications desktop-package-groups
            agent-servers agent-skills agent-models agent-instructions
            declared-skills declared-servers
            desktop-home-files desktop-etc-files desktop-asset desktop-assets
            desktop-agents bar-actions key-binding desktop-bindings editor-command desktop-commands desktop-actions desktop-autostarts desktop-pam session-utilities desktop-config-files desktop-environment
            desktop-gtk-css desktop-gtk-imports desktop-gtk-settings desktop-keyboard
            desktop-layers desktop-login-script desktop-packages desktop-reload-command
            desktop-services desktop-sessions desktop-theme desktop-themes desktop-models
            desktop-modes desktop-mode-autostarts desktop-agent-command
            desktop-ask-command desktop-xdg-name))

;;; A Home may supply applications, models and agents without a session.
;; Each role gives
;;; the short spelling, Guix field, the class allowed in it and the explanation shown to users.
(define-syntax define-roles
  (lambda (stx)
    (define (accessor id)
      (datum->syntax id (if (eq? 'agents (syntax->datum id))
                            'declared-agents
                            (symbol-append 'desktop- (syntax->datum id)))))
    (syntax-case stx ()
      ((_ type constructor maker predicate fields specs named
          ((key plural role doc) ...) extra ...)
       (with-syntax (((one ...) (map accessor #'(key ...)))
                     ((many ...) (map accessor #'(plural ...)))
                     ((raw ...) (generate-temporaries #'(plural ...))))
         #'(begin
             (eval-when (expand load eval)
               (define fields '((key . plural) ...)))
             (define specs (list (list 'key 'plural role doc) ...))
             (define-record-type* type constructor maker
               predicate
               (plural raw (default '())) ...
               extra ...)
             (export one ... many ...)
             (define (many d)
               (cond ((desktop? d) (raw d))
                     ((eq? 'key 'agent) (home-agents d))
                     (else '()))) ...
             (define (one d) (desktop-provider d 'key)) ...
             (define (named d) (list (cons 'plural (many d)) ...))))))))

(define-roles <desktop> %composition make-desktop composition? %role-fields desktop-role-specs role-entries
  ((compositor compositors <session> "Starts a compositor or a complete desktop environment.")
   (bar        bars        <bar>        "Shows the desktop panel and its controls.")
   (picker     pickers     <picker>     "Finds and launches applications.")
   (terminal   terminals   <terminal>   "Opens a shell and runs text programs.")
   (editor     editors     <editor>     "Opens files for editing.")
   (notifier   notifiers   <notifier>   "Shows notifications.")
   (lock       locks       <lock>       "Locks the screen.")
   (idler      idlers      <idle>       "Responds when the computer is idle.")
   (wallpaper  wallpapers  <wallpaper>  "Draws the desktop background.")
   (toolkit    toolkits    <toolkit>    "Applies shared settings to applications.")
   (agent      agents      <agent>      "Handles prompts and assisted tasks."))
  (mcp-servers %desktop-mcp-servers (default '()))
  (skills      %desktop-skills (default '()))
  (instructions %desktop-instructions (default #f))
  (themes      %desktop-themes      (default '()))
  (models      %desktop-models      (default '()))
  (modes       %desktop-modes      (default '()))
  (theme       %desktop-theme (default ef-dream))
  (keyboard    desktop-keyboard    (default %default-keyboard))
  (assets      %desktop-assets      (default #f))
  (sources %desktop-sources (default '()))
  (package-groups desktop-package-groups (default '()))
  (applications %desktop-applications (default '()))
  (bindings desktop-bindings (default '()))
  (selected-session selected-session (default #f))
  (server-inputs %declared-servers (default '()))
  (skill-inputs %declared-skills (default '()))
  (model-components %desktop-model-components (default '())))

(define desktop? composition?)

;; Keep old queries working for site components during the API transition.
(define-syntax-rule (shared-accessor public raw other)
  (define (public d) (if (desktop? d) (raw d) (other d))))

(shared-accessor desktop-mcp-servers %desktop-mcp-servers home-servers)
(shared-accessor desktop-skills %desktop-skills home-skills)
(shared-accessor desktop-instructions %desktop-instructions home-instructions)
(shared-accessor desktop-models %desktop-models home-models)
(shared-accessor desktop-sources %desktop-sources home-sources)
(shared-accessor desktop-assets %desktop-assets home-assets)
(shared-accessor desktop-applications %desktop-applications home-applications)
(shared-accessor declared-servers %declared-servers home-server-inputs)
(shared-accessor declared-skills %declared-skills home-skill-inputs)
(shared-accessor desktop-model-components %desktop-model-components home-model-components)

(shared-accessor desktop-modes %desktop-modes (const '()))
(shared-accessor desktop-theme %desktop-theme (const ef-dream))
(shared-accessor desktop-themes %desktop-themes (const '()))

(define* (extend-home d #:key (applications (desktop-applications d))
                      (instructions (desktop-instructions d))
                      (servers (declared-servers d)) (skills (declared-skills d))
                      (assets (desktop-assets d)))
  "Add site contributions without manufacturing an empty desktop."
  (if (desktop? d)
      (check-roles (%composition (inherit d) (applications applications)
                                 (instructions instructions) (server-inputs servers)
                                 (skill-inputs skills) (assets assets)))
      (home-components applications (home-agents d) (home-models d)
                       servers skills (home-sources d)
                       #:instructions instructions #:assets assets)))

(define (desktop-with-theme d t)
  "Render a variant while preserving the source of the site selection."
  (%composition (inherit d) (theme t)))

(define (compose-home base extra assets)
  "Combine a user's independent components with the optional desktop."
  (cond
   ((not extra) base)
   ((not base) (extend-home extra #:assets assets))
   (else
    (check-roles
     (%composition
      (inherit base)
      (instructions (or (desktop-instructions extra) (desktop-instructions base)))
      (applications (append (desktop-applications base) (desktop-applications extra)))
      (agents (append (declared-agents base) (declared-agents extra)))
      (models (append (desktop-models base) (desktop-models extra)))
      (server-inputs (append (declared-servers base) (declared-servers extra)))
      (skill-inputs (append (declared-skills base) (declared-skills extra)))
      (sources (append (desktop-sources base) (desktop-sources extra))))))))

;; The renderer and the inspection tools consume these same lists.
(define (selection client kind requested available name)
  (if (not requested) available
      (map (lambda (key)
             (or (find (lambda (item) (string=? key (name item))) available)
                 (error "unknown agent resource" (component-name client) kind key)))
           requested)))

(define (agent-servers a d)
  (selection a 'server (agent-server-names a) (desktop-mcp-servers d) mcp-server-name))

(define (agent-skills a d)
  (selection a 'skill (agent-skill-names a) (desktop-skills d) skill-name))

(define-generic agent-models)
(define-method (agent-models (a <agent>) d)
  "Select the models available to agent A in this Home."
  (selection a 'model (agent-model-names a) (desktop-models d) model-name))

(define (agent-instructions a d)
  (let ((instructions (desktop-instructions d)))
    (if (procedure? instructions) (instructions a d) instructions)))

(define (desktop-source d field)
  "The most recent declaration of FIELD, retained through inheritance."
  (assq-ref (desktop-sources d) field))

(define (with-components session . choices)
  "Return a copy of SESSION with explicit local components. All other
components, bindings and theme settings come from the shared desktop."
  (unless (is-a? session <session>) (error "expected a session" session))
  (check-keywords choices)
  (let ((result (shallow-clone session)))
    (let loop ((args choices) (settings (session-components session)))
      (if (null? args)
          (begin (slot-set! result 'components settings) result)
          (let* ((role (keyword->symbol (car args)))
                 (spec (assq role desktop-role-specs))
                 (choice (cadr args)))
            (unless (and spec (not (eq? role 'compositor))
                         (not (memq role (component-provides session))))
              (error "unknown or built-in session component" (component-name session) role))
            (when (and choice (not (is-a? choice (third spec))))
              (error "wrong session component" role (class-name (third spec)) choice))
            (loop (cddr args) (acons role choice (assq-remove! (list-copy settings) role))))))))

(define-generic session-component)
(define-method (session-component (session <session>) role shared)
  "Select ROLE for SESSION. Specialize on the session and shared component
classes to adapt a choice without teaching the site about either implementation."
  (let ((local (assq role (session-components session))))
    (cond ((memq role (component-provides session)) session)
          (local (cdr local))
          (else shared))))

(define (check-roles d)
  (unless (every (lambda (c) (is-a? c <application>)) (desktop-applications d))
    (error "expected application components" (desktop-applications d)))
  (let ((names (map component-name (desktop-applications d))))
    (unless (= (length names) (length (delete-duplicates names)))
      (error "repeated application" names)))
  (for-each
   (lambda (spec entry)
     (let ((role (car spec)) (class (third spec)) (items (cdr entry)))
       (unless (list? items) (error "expected a list of programs for role" role))
       (when (and (not (memq role '(compositor agent))) (pair? items) (pair? (cdr items)))
         (error "choose one component for this role, install others as applications" role))
       (for-each (lambda (c)
                   (unless (is-a? c class)
                     (error "wrong program for role" role (class-name class) c)))
                 items)
       (let ((names (map component-name items)))
         (unless (= (length names) (length (delete-duplicates names)))
           (error "repeated program in role" role names)))))
   desktop-role-specs (role-entries d))
  (for-each
   (lambda (session)
     (let ((roles (component-provides session)))
       (unless (and (list? roles)
                    (every (lambda (r) (and (not (eq? r 'compositor))
                                             (assq r desktop-role-specs))) roles)
                    (= (length roles) (length (delete-duplicates roles))))
         (error "invalid built-in desktop roles" (component-name session) roles))))
   (desktop-compositors d))
  ;; Keep the effective values in the public record slots. Guile can inline
  ;; accessors in compiled clients. Inheritance always starts from the site's
  ;; inputs so replacing applications cannot retain or duplicate contributions.
  ;; Allocate the provider once. Session and theme views inherit its identity
  ;; even when a caller is exploring objects outside a build transaction.
  (let* ((d (%composition (inherit d)
                          (model-components (model-components (desktop-models d)))))
         (owners (desktop-all d))
         (servers (append (declared-servers d) (append-map component-servers owners)))
         (resources (append (declared-skills d) (append-map component-skills owners))))
    (let ((seen '()))
      (for-each
       (lambda (c)
         (let* ((name (component-name c)) (other (assq-ref seen name)))
           (when other
             (error "conflicting component instances, share one value or use distinct names"
                    name (class-name (class-of other)) (class-name (class-of c))))
           (set! seen (acons name c seen))))
       owners))
    (validate-resources 'server servers mcp-server-name)
    (validate-resources 'skill resources skill-name)
    (validate-models (desktop-models d))
    (%composition (inherit d) (mcp-servers servers) (skills resources))))

;; Ordinary Guix inheritance. Store the origin of each declaration for help.
(define-syntax desktop
  (lambda (stx)
    (define (expand label parent clauses)
      (define (role-field key)
        (if (eq? key 'session) 'compositors (assq-ref %role-fields key)))
      (define (field clause)
        (let ((key (car (syntax->datum clause))))
          (or (role-field key) key)))
      (define (lower clause)
        (syntax-case clause ()
          ((key value ...)
           (case (syntax->datum #'key)
             ((mcp-servers) #'(server-inputs value ...))
             ((skills) #'(skill-inputs value ...))
             (else
              (if (role-field (syntax->datum #'key))
                  #`(#,(datum->syntax #'key (field clause)) (list value ...))
                  clause))))))
      (define (origin clause)
        (let* ((loc (or (syntax-source clause) (syntax-source stx) '()))
               (file (declaration-file (assq-ref loc 'filename)))
               (line (assq-ref loc 'line)))
          (list (field clause) label file (and line (1+ line)))))
      (let ((keys (map field clauses)))
        (unless (= (length keys) (length (delete-duplicates keys)))
          (syntax-violation 'desktop "a field was declared twice" stx)))
      (with-syntax (((entry ...) (map lower clauses))
                    (sources* (datum->syntax stx (map origin clauses))))
        (if parent
            #`(let ((base #,parent))
                (check-roles
                 (%composition (inherit base)
                               (selected-session #f)
                               (sources (append 'sources* (desktop-sources base))) entry ...)))
            #'(check-roles (%composition (sources 'sources*) entry ...)))))
    (syntax-case stx ()
      ((_ #:name name (tag base) rest ...)
       (eq? 'inherit (syntax->datum #'tag))
       (expand (syntax->datum #'name) #'base #'(rest ...)))
      ((_ #:name name rest ...) (expand (syntax->datum #'name) #f #'(rest ...)))
      ((_ (tag base) rest ...)
       (eq? 'inherit (syntax->datum #'tag))
       (expand #f #'base #'(rest ...)))
      ((_ rest ...) (expand #f #f #'(rest ...))))))

(define-syntax-rule (define-desktop name clause ...)
  (define name (desktop #:name name clause ...)))

(define* (desktop-asset d rel #:key recursive?)
  "REL, a path under D's asset directory, as a local-file."
  (unless (desktop-assets d)
    (error "desktop has no assets directory" rel))
  (local-file (canonicalize-path (string-append (desktop-assets d) "/" rel))
              #:recursive? recursive?))

(define (desktop-named-roles d)
  ;; Start notifications before the panel, which may send them on startup.
  (let ((entries (role-entries d)))
    (cons* (car entries) (assq 'notifiers entries)
           (delq (assq 'notifiers entries) (cdr entries)))))

(define (desktop-roles d)
  "Return D's role lists, in startup order.  Autostart order follows this
list, so the notifier and the bar come up before the wallpaper."
  (map cdr (desktop-named-roles d)))

(define (installed-roles d)
  "Group installed programs by role across logins, including local choices.
A built-in role already appears under its session. Keep additional clients."
  (let ((sessions (desktop-compositors d)))
    (if (null? sessions) (desktop-named-roles d)
        (map (lambda (entry provider)
               (let ((role (car provider)))
                 (cons (car entry)
                       (delete-duplicates
                        (append (filter-map
                                 (lambda (session)
                                   (let ((c (desktop-provider d role #:session session)))
                                     (and (or (eq? role 'compositor) (not (eq? c session))) c)))
                                 sessions)
                                (if (eq? role 'agent) (cdr entry) '()))
                        eq?))))
             (desktop-named-roles d) (desktop-providers d)))))

(define (desktop-agents d)
  "All clients configured for this user, including login-specific clients."
  (if (home-components? d) (home-agents d)
      (assq-ref (installed-roles d) 'agents)))

(define (desktop-all d)
  "The same set of installed components for Guix, help and agents."
  (if (home-components? d) (home-members d)
      (delete-duplicates
       (append (append-map cdr (installed-roles d))
               (desktop-applications d) (desktop-model-components d))
       eq?)))

(define (desktop-session d)
  "The session being rendered, or the default login."
  (and (desktop? d) (or (selected-session d) (primary (desktop-compositors d)))))

(define (declared-session d s)
  (and s (or (and (memq s (desktop-compositors d)) s)
             (find (lambda (item) (eq? (component-name item) (component-name s)))
                   (desktop-compositors d))
             (error "undeclared session" (component-name s)))))

(define (configured-instance d choice)
  ;; An independent application can configure the default already selected
  ;; by the desktop. It never chooses a different editor or other role.
  (and choice
       (or (and (eq? choice (component-default choice))
                (find (lambda (app)
                        (and (eq? choice (component-default app))
                             (eq? (component-name choice) (component-name app))))
                      (desktop-applications d)))
           choice)))

(define* (desktop-provider d role #:key (session (desktop-session d)))
  "Resolve ROLE by dispatch on the login and its shared component."
  (let ((s (declared-session d session)) (spec (assq role desktop-role-specs)))
    (cond ((memq role '(session compositor)) s)
          ((not spec) (error "unknown desktop role" role))
          (else
           (let* ((shared (primary (assq-ref (role-entries d) (second spec))))
                  (component (configured-instance d shared))
                  (answer (if s (resolve session-component s role component) component)))
             (unless (or (not answer) (is-a? answer (third spec))
                         (and (eq? answer s) (memq role (component-provides s))))
               (error "invalid session component" role answer))
             (configured-instance d answer))))))

(define (desktop-external d role)
  "The external program for ROLE. A built-in behavior has no separate command."
  (let ((p (desktop-provider d role)))
    (and (not (eq? p (desktop-session d))) p)))

(define* (desktop-providers d #:key (session (desktop-session d)))
  "Session providers in startup order."
  (map (lambda (entry)
         (let ((role (car (find (lambda (p) (eq? (cdr p) (car entry))) %role-fields))))
           (cons role (desktop-provider d role #:session session))))
       (desktop-named-roles d)))

(define (desktop-primaries d)
  "Only selected providers own session behavior."
  (delete-duplicates (filter-map cdr (desktop-providers d)) eq?))

(define (desktop-command-providers d)
  "Independent tools may expose their own commands. Only the selected
editor, terminal or picker supplies the corresponding session operation."
  (delete-duplicates
   (append (desktop-primaries d) (desktop-model-components d)
           (if (desktop? d)
               (remove (lambda (app)
                         (any (lambda (spec) (is-a? app (third spec))) desktop-role-specs))
                       (desktop-applications d))
               (desktop-applications d))) eq?))

(define (desktop-active d)
  "Shared services include explicitly installed applications."
  (delete-duplicates
   (append (desktop-applications d) (desktop-model-components d)
           (if (null? (desktop-compositors d))
               (desktop-primaries d)
               (append-map (lambda (s) (desktop-primaries (desktop-for-session d s)))
                           (desktop-compositors d)))) eq?))

(define (desktop-alternatives d)
  "Additional installations, in role order. No automatic failover."
  (lset-difference eq? (desktop-all d) (desktop-command-providers d)))

(define (primary lst) (and (pair? lst) (car lst)))

(define (desktop-for-session d session)
  "Render one login without changing the order or membership of the desktop."
  (let ((s (declared-session d session)))
    (unless s (error "expected a session"))
    (if (eq? s (desktop-session d)) d
        (%composition (inherit d) (selected-session s)))))

(define-generic session-start)
(define-method (session-start (session <session>) (c <component>) d)
  "Command to start C in SESSION, or #f if the session handles it."
  (and (not (any (lambda (role)
                   (is-a? c (third (assq role desktop-role-specs))))
                 (component-provides session)))
       (component-autostart c d)))

(define-generic open-editor)
(define-method (open-editor (editor <editor>) terminal)
  "Graphical launch command for EDITOR with TERMINAL, which may be #f."
  (component-launch editor))

(define (role-command d role name)
  (let* ((c (desktop-external d role))
         (i (and c (find (lambda (i) (eq? (command-name i) name))
                         (resolve component-commands c d)))))
    (and i (command-invocation i))))

(define (desktop-picker-launch d)
  (role-command d 'picker 'pick-application))

(define (desktop-editor-launch d)
  (role-command d 'editor 'open-editor))

(define (desktop-xdg-name d)
  (component-xdg-name (desktop-compositor d)))

(define (desktop-agent-command d)
  (role-command d 'agent 'open-agent))

(define (desktop-ask-command d)
  (let ((a (desktop-external d 'agent)) (exec (desktop-terminal-exec d)))
    (and a exec (string-append exec " " (component-ask a)))))

(define (terminal-exec t)
  "Command prefix that runs a program in terminal T."
  (let ((flag (component-exec-flag t)))
    (if flag (string-append (component-launch t) " " flag) (component-launch t))))

(define (desktop-terminal-exec d)
  (and=> (desktop-external d 'terminal) terminal-exec))

;;; the four things the home environment asks a whole desktop for. Each is an
;;; append-map over the components; none of them names a program.

(define (desktop-packages d)
  "Package specifications for every component D declares."
  (delete-duplicates
   (append-map (lambda (c) (resolve component-packages c)) (desktop-all d))))

(define (desktop-config-files d)
  "Render the configuration of each installed program once."
  (append-map (lambda (c) (resolve component-config-files c d)) (desktop-all d)))

(define (desktop-home-files d)
  (append-map (lambda (c) (resolve component-home-files c d)) (desktop-all d)))

(define (desktop-etc-files d)
  (append-map (lambda (c) (resolve component-etc-files c d)) (desktop-all d)))

(define (desktop-services d)
  "Provide the services needed by any of the offered sessions."
  (append (append-map (lambda (c) (resolve component-install-services c d)) (desktop-all d))
          (append-map (lambda (c) (resolve component-services c d)) (desktop-active d))))

(define (desktop-mode-autostarts d)
  (if (null? (desktop-modes d)) '() (list "dots-mode --login")))

(define-method (component-commands (c <terminal>) d)
  (list (command #:name 'open-terminal #:description "Open a terminal."
                #:command (component-launch c))))

(define* (picker-command #:optional launch)
  (command #:name 'pick-application #:description "Choose an application."
          #:command launch #:native? (not launch)))

(define* (lock-command #:optional launch)
  (command #:name 'lock-screen #:description "Lock this session."
          #:command launch #:native? (not launch)))

(define-method (component-commands (c <picker>) d)
  (list (picker-command (component-launch c))))

(define-method (component-commands (c <lock>) d)
  (list (lock-command (component-command c))))

(define-method (component-commands (c <desktop-environment>) d)
  ;; An integrated session can specialize this method to expose a callable
  ;; interface. Its built-ins have no external launch command by default.
  (let ((roles (component-provides c)))
    (filter identity (list (and (memq 'picker roles) (picker-command))
                           (and (memq 'lock roles) (lock-command))))))

(define* (editor-command c d #:key (requires '()) (unavailable "No graphical editor launch is configured."))
  (let ((invocation (if (desktop-session d)
                        (open-editor c (desktop-external d 'terminal))
                        (component-command c))))
    (command #:name 'open-editor #:description "Open the editor, optionally with a file."
            #:file? #t #:command invocation #:requires requires
            #:unavailable (and (not invocation) unavailable))))

(define-method (component-commands (c <editor>) d)
  (list (editor-command c d)))

(define-method (component-commands (c <agent>) d)
  (let ((exec (desktop-terminal-exec d)))
    (list (command #:name 'open-agent #:description "Start the selected agent in a terminal."
                  #:command (and exec (string-append exec " " (component-launch c)))
                  #:unavailable (and (not exec) "A terminal is required.")))))

(define (session-utilities capture)
  "Desktop actions shared by sessions with playerctl and a region capture tool."
  (list (command #:name 'capture-region #:description "Select an area to copy as an image."
                 #:command capture)
        (command #:name 'play-pause #:description "Play or pause the current media player."
                 #:command "playerctl play-pause")
        (command #:name 'next-track #:description "Skip to the next track."
                 #:command "playerctl next")
        (command #:name 'previous-track #:description "Return to the previous track."
                 #:command "playerctl previous")))

(define (desktop-commands d)
  "Pairs of provider and command for this session. Alternatives have no authority
to override the selected provider. Reject duplicate names before rendering."
  (let ((seen '()))
    (append-map
     (lambda (c)
       (map (lambda (i)
              (let ((name (command-name i)))
                (when (memq name seen) (error "duplicate command in session" name))
                (set! seen (cons name seen))
                (cons c i)))
            (resolve component-commands c d)))
     (desktop-command-providers d))))

;; A single bar configuration may serve several logins. Delegate buttons
;; whose actions differ to the installed session-aware command runner.
(define (bar-actions bar d)
  (let* ((views (filter-map
                 (lambda (s)
                   (let ((view (desktop-for-session d s)))
                     (and (eq? bar (desktop-bar view)) (component-uses bar view))))
                 (desktop-compositors d)))
         (base (if (null? views) (component-uses bar d) (car views))))
    (map (lambda (row)
           (if (every (lambda (uses) (equal? row (assq (car row) uses))) views)
               row
               (list (car row) (second row)
                     (string-append "dots-home run " (symbol->string (fourth row))))))
         base)))

(define-method (component-commands (session <compositor>) d)
  (let ((quit (component-quit session)))
    (if quit
        (cons (command #:name 'quit-session #:description "End this graphical session."
                       #:command quit)
              (next-method))
        (next-method))))

(define* (key-binding chord command #:optional value)
  "Bind a portable Mod chord to a named operation and optional argument.
Managed sessions translate the chord. The installed command checks VALUE."
  (unless (and (string? chord)
               (string-match "^Mod\\+((Shift|Ctrl|Alt)\\+)*[A-Za-z0-9_]+$" chord)
               (symbol? command)
               (string-match "^[a-z][a-z0-9-]*$" (symbol->string command))
               (or (not value) (and (string? value)
                                    (not (string-any char-set:iso-control value)))))
    (error "invalid key binding" chord command value))
  (list #f chord
        (string-append "dots-home run " (symbol->string command)
                       (if value (string-append " -- " (shell-word value)) ""))
        command value))

(define (desktop-actions d)
  "A single set of named operations shared by the managed compositors."
  (define (binding role chord name)
    (list role chord (role-command d role name) name))
  (let* ((extra (desktop-bindings d))
         (keys (map second extra))
         (defaults (list (binding 'terminal "Mod+Return" 'open-terminal)
                         (binding 'picker "Mod+D" 'pick-application)
                         (binding 'picker "Mod+P" 'pick-command)
                         (binding 'editor "Mod+E" 'open-editor)
                         (binding 'lock "Mod+Escape" 'lock-screen))))
    (unless (= (length keys) (length (delete-duplicates keys string-ci=?)))
      (error "repeated key binding" keys))
    (append (remove (lambda (b) (member (second b) keys string-ci=?)) defaults)
            extra)))

(define (desktop-autostarts d)
  "The commands the compositor spawns at session start, in role order."
  (let ((session (desktop-compositor d)))
    (append (filter-map (lambda (c)
                          (if session (session-start session c d)
                              (component-autostart c d)))
                        (desktop-primaries d))
            (desktop-mode-autostarts d))))

(define (desktop-gtk-css d)
  "Extra GTK3 rules contributed by D's components."
  (filter-map component-gtk-css (desktop-active d)))

(define (desktop-gtk-imports d)
  "Stylesheets D's components keep next to gtk.css."
  (filter-map component-gtk-import (desktop-active d)))

(define (desktop-layers d)
  "Every layer-shell surface D's components declare."
  (append-map component-layers (desktop-primaries d)))

(define (desktop-reload-command d)
  "One shell command that reloads every primary that can be reloaded."
  (string-join (filter-map component-reload (desktop-primaries d)) "; "))

(define (desktop-environment d)
  "Environment variables D's primaries put in every login shell."
  (append-map component-environment
              (if (desktop-session d) (desktop-command-providers d) (desktop-active d))))

(define (session-environment d session)
  "Environment for SESSION. A plain login keeps the primary choices."
  (desktop-environment (desktop-for-session d session)))

(define (desktop-login-script d)
  "What a login shell does on a bare tty1, where no display manager handed off
a session: set the identity that path lacks and start D's compositor."
  (if (not (desktop-session d)) ""
      (format #f "\
if [ -z \"$DISPLAY\" ] && [ \"$(tty)\" = /dev/tty1 ]; then
    export XDG_CURRENT_DESKTOP=~a
    export XDG_SESSION_TYPE=~a
    exec ~a
fi
"
          (desktop-xdg-name d)
          (component-session-type (desktop-session d))
          (let ((cmd (component-launch (desktop-compositor d))))
            (if (eq? 'x11 (component-session-type (desktop-session d)))
                (string-append "startx \"$(command -v " cmd ")\"")
                cmd)))))

(define (desktop-sessions d)
  (filter-map (lambda (c) (resolve component-session c d)) (desktop-compositors d)))

(define (desktop-gtk-settings d)
  (append-map component-gtk-settings (desktop-active d)))

(define (desktop-pam d)
  "PAM service names D's components authenticate through."
  (delete-duplicates (append-map component-pam (desktop-all d))))
