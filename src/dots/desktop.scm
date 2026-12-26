(define-module (dots desktop)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (guix records)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (dots component intent)
  #:use-module (dots component agent base)
  #:use-module (dots component agent models)
  #:use-module (dots component)
  #:use-module (dots home)
  #:re-export (home-components)
  #:use-module (dots site input)
  #:export (desktop desktop? desktop-with-theme compose-home extend-home session-environment define-desktop desktop-role-specs desktop-source
            desktop-named-roles desktop-roles desktop-all desktop-primaries desktop-active
            desktop-session desktop-provider desktop-providers desktop-external desktop-session-roles
            desktop-model-components desktop-alternatives desktop-for-session desktop-editor-launch
            session-start open-editor terminal-exec desktop-terminal-exec
            desktop-mcp-servers desktop-skills desktop-instructions desktop-applications
            agent-servers agent-skills agent-models agent-instructions
            declared-skills declared-servers
            desktop-home-files desktop-etc-files desktop-asset desktop-assets
            editor-intent desktop-intents desktop-commands role-command-name desktop-actions desktop-autostarts desktop-pam desktop-config-files desktop-environment
            desktop-gtk-css desktop-gtk-imports desktop-gtk-settings desktop-keyboard
            desktop-layers desktop-login-script desktop-packages desktop-reload-command
            desktop-services desktop-sessions desktop-theme desktop-themes desktop-models
            desktop-profiles desktop-profile-autostarts desktop-agent-command
            desktop-ask-command desktop-xdg-name))

;;; A Home may supply applications, models and agents without a session.
;; Each role gives
;;; the short spelling, Guix field, the class allowed in it and the explanation shown to users.
(define-syntax define-roles
  (lambda (stx)
    (define (accessor id)
      (datum->syntax id (symbol-append 'desktop- (syntax->datum id))))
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
  (profiles    %desktop-profiles    (default '()))
  (theme       %desktop-theme (default #f))
  (keyboard    desktop-keyboard    (default %default-keyboard))
  (assets      %desktop-assets      (default #f))
  (sources %desktop-sources (default '()))
  (applications %desktop-applications (default '()))
  (session-roles %desktop-session-roles (default '()))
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
(shared-accessor desktop-session-roles %desktop-session-roles (const '()))
(shared-accessor desktop-profiles %desktop-profiles (const '()))
(shared-accessor desktop-theme %desktop-theme (const #f))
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
      (applications (append (desktop-applications base) (desktop-applications extra)))
      (agents (append (desktop-agents base) (desktop-agents extra)))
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
  (selection a 'model (agent-model-names a) (desktop-models d) model-name))

(define (agent-instructions a d)
  (let ((instructions (desktop-instructions d)))
    (if (procedure? instructions) (instructions a d) instructions)))

(define (desktop-source d field)
  "The most recent declaration of FIELD, retained through inheritance."
  (assq-ref (desktop-sources d) field))

(define (inherit-roles d fields)
  ;; Removing a session also removes its inherited local choices. Explicit
  ;; overrides are always validated, including unknown sessions.
  (if (and (assq 'compositors fields) (not (assq 'session-roles fields)))
      (let ((names (map component-name (desktop-compositors d))))
        (%composition (inherit d)
                  (session-roles (filter (lambda (entry) (memq (car entry) names))
                                         (desktop-session-roles d)))))
      d))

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
  (let ((sessions (map component-name (desktop-compositors d))))
    (define (unique entries)
      (unless (and (list? entries) (every pair? entries)
                   (= (length entries) (length (delete-duplicates (map car entries)))))
        (error "invalid or repeated session role" entries)))
    (unique (desktop-session-roles d))
    (for-each
     (lambda (entry)
       (unless (memq (car entry) sessions) (error "undeclared session" (car entry)))
       (unique (cdr entry))
       (for-each
        (lambda (binding)
          (let ((role (car binding)) (target (cdr binding)))
            (unless (and (assq role desktop-role-specs) (not (eq? role 'compositor))
                         (not (memq role (component-provides
                                          (find (lambda (s) (eq? (car entry) (component-name s)))
                                                (desktop-compositors d)))))
                         (or (not target)
                             (memq target (map component-name
                                               (assq-ref (role-entries d)
                                                         (assq-ref %role-fields role))))))
              (error "invalid session role selection" (car entry) binding))))
        (cdr entry)))
     (desktop-session-roles d)))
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
    (validate-resources 'server servers mcp-server-name)
    (validate-resources 'skill resources skill-name)
    (validate-models (desktop-models d))
    (%composition (inherit d) (mcp-servers servers) (skills resources))))

;; The Guix spelling (editors (list emacs vim)) remains available for
;; computed lists. The short spelling (editor emacs vim) expands to it.
(define-syntax desktop
  (lambda (stx)
    (define (expand label parent clauses)
      (define (role-field key)
        (if (eq? key 'session) 'compositors (assq-ref %role-fields key)))
      (define (field clause)
        (let ((key (car (syntax->datum clause))))
          (or (role-field key) (and (eq? key 'modes) 'profiles) key)))
      (define (lower clause)
        (syntax-case clause ()
          ((key value ...)
           (case (syntax->datum #'key)
             ((modes) #'(profiles value ...))
             ((mcp-servers) #'(server-inputs value ...))
             ((skills) #'(skill-inputs value ...))
             (else
              (if (role-field (syntax->datum #'key))
                  #`(#,(datum->syntax #'key (field clause)) (list value ...))
                  clause))))))
      (define (origin clause)
        (let* ((loc (or (syntax-source clause) (syntax-source stx) '()))
               ;; Guix can report a load-path-relative name for a file
               ;; target and an absolute name for the same -e expression.
               (source (assq-ref loc 'filename))
               (file (or (and source (not (absolute-file-name? source))
                              (and=> (search-path %load-path source)
                                     canonicalize-path))
                         source))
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
                 (inherit-roles
                  (%composition (inherit base)
                            (sources (append 'sources* (desktop-sources base))) entry ...)
                  'sources*)))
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

(define (desktop-all d)
  "Every component D declares, including explicit alternatives."
  (if (home-components? d) (home-members d)
      (append (concatenate (desktop-roles d)) (desktop-applications d)
              (desktop-model-components d))))

(define (desktop-session d)
  "The primary session, or #f on a desktop without a session."
  (primary (desktop-compositors d)))

(define* (desktop-provider d role #:key (session (desktop-session d)))
  "Resolve the provider for ROLE. A native behavior belongs to SESSION."
  (when (and session (not (memq session (desktop-compositors d))))
    (error "undeclared session" (component-name session)))
  (cond ((memq role '(session compositor)) session)
        ((not (assq role desktop-role-specs)) (error "unknown desktop role" role))
        ((and session (memq role (component-provides session))) session)
        (else
         (let* ((items (assq-ref (role-entries d) (assq-ref %role-fields role)))
                (table (and session (assq-ref (desktop-session-roles d)
                                              (component-name session))))
                (choice (and table (assq role table))))
           (if choice
               (find (lambda (c) (eq? (component-name c) (cdr choice))) items)
               (primary items))))))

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
  "Active components, counting a multi-role provider only once."
  (delete-duplicates (append (filter-map cdr (desktop-providers d))
                             (desktop-applications d)
                             (desktop-model-components d)) eq?))

(define (desktop-active d)
  "Components selected in at least one session. Shared Home services exist once."
  (if (null? (desktop-compositors d))
      (desktop-primaries d)
      (delete-duplicates
       (append-map (lambda (s) (desktop-primaries (desktop-for-session d s)))
                   (desktop-compositors d)) eq?)))

(define (desktop-alternatives d)
  "Additional installations, in role order. No automatic failover."
  (lset-difference eq? (desktop-all d) (desktop-primaries d)))

(define (primary lst) (and (pair? lst) (car lst)))

(define (desktop-for-session d session)
  "Render SESSION as itself even when a different compositor is primary."
  (unless (memq session (desktop-compositors d))
    (error "undeclared session" session))
  (if (eq? session (desktop-compositor d))
      d
      (%composition (inherit d)
                (compositors (cons session (delq session (desktop-compositors d)))))))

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
         (i (and c (find (lambda (i) (eq? (intent-name i) name))
                         (resolve component-intents c d)))))
    (and i (intent-command i))))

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
  "home-xdg-configuration-files entries for every component D declares, so an
alternative keeps its config and switching to it is a one-line change."
  (append-map (lambda (c) (resolve component-config-files c d)) (desktop-all d)))

(define (desktop-home-files d)
  (append-map (lambda (c) (resolve component-home-files c d)) (desktop-all d)))

(define (desktop-etc-files d)
  (append-map (lambda (c) (resolve component-etc-files c d)) (desktop-all d)))

(define (desktop-services d)
  "Provide the services needed by any of the offered sessions."
  (append (append-map (lambda (c) (resolve component-install-services c d)) (desktop-all d))
          (append-map (lambda (c) (resolve component-services c d)) (desktop-active d))))

(define (desktop-profile-autostarts d)
  (if (null? (desktop-profiles d)) '() (list "dots-profile --login")))

(define-method (component-intents (c <terminal>) d)
  (list (intent #:name 'open-terminal #:description "Open a terminal."
                #:command (component-launch c))))

(define* (picker-command #:optional launch)
  (intent #:name 'pick-application #:description "Choose an application."
          #:command launch #:native? (not launch)))

(define* (lock-command #:optional launch)
  (intent #:name 'lock-screen #:description "Lock this session."
          #:command launch #:native? (not launch)))

(define-method (component-intents (c <picker>) d)
  (list (picker-command (component-launch c))))

(define-method (component-intents (c <lock>) d)
  (list (lock-command (component-command c))))

(define-method (component-intents (c <desktop-environment>) d)
  ;; An integrated session can specialize this method to expose a callable
  ;; interface. Its built-ins have no external launch command by default.
  (let ((roles (component-provides c)))
    (filter identity (list (and (memq 'picker roles) (picker-command))
                           (and (memq 'lock roles) (lock-command))))))

(define* (editor-intent c d #:key (requires '()) (unavailable "No graphical editor launch is configured."))
  (let ((command (open-editor c (desktop-external d 'terminal))))
    (intent #:name 'open-editor #:description "Open the editor, optionally with a file."
            #:file? #t #:command command #:requires requires
            #:unavailable (and (not command) unavailable))))

(define-method (component-intents (c <editor>) d)
  (list (editor-intent c d)))

(define-method (component-intents (c <agent>) d)
  (let ((exec (desktop-terminal-exec d)))
    (list (intent #:name 'open-agent #:description "Start the selected agent in a terminal."
                  #:command (and exec (string-append exec " " (component-launch c)))
                  #:unavailable (and (not exec) "A terminal is required.")))))

(define (desktop-commands d)
  "Pairs of provider and intent for this session. Alternatives have no authority
to override the selected provider. Reject duplicate names before rendering."
  (let ((seen '()))
    (append-map
     (lambda (c)
       (map (lambda (i)
              (let ((name (intent-name i)))
                (when (memq name seen) (error "duplicate command in session" name))
                (set! seen (cons name seen))
                (cons c i)))
            (resolve component-intents c d)))
     (desktop-primaries d))))

(define desktop-intents desktop-commands)

(define (role-command-name role)
  (assq-ref '((terminal . open-terminal) (picker . pick-application)
              (editor . open-editor) (lock . lock-screen) (agent . open-agent)) role))

(define (desktop-actions d)
  "Common launch actions. A session translates Mod into its native modifier."
  (define (binding role chord)
    (list role chord (role-command d role (role-command-name role))))
  (list (binding 'terminal "Mod+Return") (binding 'picker "Mod+D")
        (binding 'editor "Mod+E") (binding 'lock "Mod+Escape")))

(define (desktop-autostarts d)
  "The commands the compositor spawns at session start, in role order."
  (let ((session (desktop-compositor d)))
    (append (filter-map (lambda (c)
                          (if session (session-start session c d)
                              (component-autostart c d)))
                        (desktop-primaries d))
            (desktop-profile-autostarts d))))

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
  (append-map component-environment (desktop-primaries d)))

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
    export XDG_SESSION_TYPE=wayland
    exec ~a
fi
"
          (desktop-xdg-name d)
          (component-launch (desktop-compositor d)))))

(define (desktop-sessions d)
  (filter-map (lambda (c) (resolve component-session c d)) (desktop-compositors d)))

(define (desktop-gtk-settings d)
  (append-map component-gtk-settings (desktop-active d)))

(define (desktop-pam d)
  "PAM service names D's components authenticate through."
  (delete-duplicates (append-map component-pam (desktop-all d))))
