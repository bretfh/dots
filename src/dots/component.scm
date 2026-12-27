;;; A role describes behavior. A component can provide a single program or
;;; an entire desktop environment with several built-in behaviors.
;;;
;;; Every question is a generic with a default on <component>, so a program
;;; defines only what differs from the default. Role classes carry defaults
;;; too -- a <bar> autostarts, a <terminal> does not -- so most programs are
;;; a class, a value, and one or two methods, written beside the config
;;; generator they already have in its own module.
;;;
;;; A desktop selects one component for each behavior. A configured program
;;; can also be installed independently, including its own Home services.
;;; Session-specific interactions are methods in (dots desktop) and the
;;; participating modules, separate from a component's own answers.
;;;
;;; Two ways to get this wrong, both silent:
;;;
;;;   - a generic is defined ONCE, here. Program modules import it and only
;;;     ever `define-method'. A second `define-generic' of the same name makes
;;;     a distinct generic, and dispatch splits with no error.
;;;
;;;   - a method must take the same number of arguments as the default below.
;;;     A `(define-method (component-autostart (c <emacs>)) ...)' against a
;;;     two-argument generic is not an override, it is an unrelated method that
;;;     never runs -- the default fires instead and the program quietly drops
;;;     out of the startup list. define-component checks this at expansion.

(define-module (dots component)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (dots desktop theme base)
  #:export (session-components define-component
            <component> <application> <system-application> <session> <desktop-environment> <compositor> <bar> <picker> <terminal> <editor>
            <notifier> <lock> <idle> <wallpaper> <toolkit> <agent>
            component-name component-access action-command
            agent agent-server-names agent-skill-names agent-model-names))

;;; the component classes: one root, one class per role of <desktop>

(define-class <component> ()
  (name #:init-keyword #:name #:getter component-name))

(define-class <application> (<component>))
(define-class <system-application> (<component>)
  (access #:init-keyword #:access #:init-value '() #:getter component-access))
(define-class <session> (<component>)
  ;; A local choice, if any, belongs to this instance. Sessions never
  ;; look up their own name in a separate table in the user's site.
  (components #:init-value '() #:getter session-components))
(define-class <compositor> (<session>))
(define-class <desktop-environment> (<session>))
(define-class <bar>        (<application>))
(define-class <picker>     (<application>))
(define-class <terminal>   (<application>))
(define-class <editor>     (<application>))
(define-class <notifier>   (<application>))   ; mako
(define-class <lock>       (<application>))   ; gtklock
(define-class <idle>       (<application>))   ; swayidle
(define-class <wallpaper>  (<application>))   ; swaybg
(define-class <toolkit>    (<application>))   ; gtk -- skins apps, runs nothing
(define-class <agent> (<component>)
  (servers #:init-value #f #:getter agent-server-names)
  (skills #:init-value #f #:getter agent-skill-names)
  (models #:init-value #f #:getter agent-model-names))

(define* (agent client #:key servers skills models)
  "Restrict a copy of CLIENT to the named resources. Omit a list to share
the site's selections. An empty list opts out of that category."
  (unless (is-a? client <agent>) (error "expected an agent" client))
  (let ((result (shallow-clone client)))
    (for-each
     (lambda (key values)
       (when values
         (unless (and (list? values) (every string? values)
                      (= (length values) (length (delete-duplicates values))))
           (error "expected distinct resource names" key values))
         (slot-set! result key values)))
     '(servers skills models) (list servers skills models))
    result))


;;; the questions. One generic each, each with a default, so adding a question
;;; later needs no edit to any existing component.

(define-syntax define-questions
  (lambda (stx)
    (syntax-case stx ()
      ((_ arities ((name self arg ...) doc body ...) ...)
       (with-syntax (((generic ...)
                      (map (lambda (id)
                             (datum->syntax id (symbol-append 'component- (syntax->datum id))))
                           #'(name ...)))
                     ((arity ...)
                      (map length (syntax->datum #'((self arg ...) ...)))))
         #'(begin
             (eval-when (expand load eval)
               (define arities '((name . arity) ...)))
             (export generic ...)
             (define-generic generic) ...
             (define-method (generic (self <component>) arg ...)
               doc body ...) ...))))))

(define-questions %question-arity
  ((groups c user)
    "Supplementary login groups required by USER's selection of C."
    '())

  ((service-inputs c)
    "Package inputs used by a service, without adding them to a profile."
    '())

  ((listener c)
    "Return (address port) for a TCP service or #f when no listener is needed."
    #f)

  ((system-dependencies c)
    "Guix service types required with default values unless already supplied."
    '())

  ((system-services c machine)
    "Guix System services required by this session or application on MACHINE."
    (if (is-a? c <system-application>)
        (error "missing system-services method" (component-name c))
        '()))

  ((inputs c)
    "Return a file selection rule for this instance, or #f for no imports."
    #f)

  ((description c)
    "How this implementation supplies its role, including any site inputs."
    #f)

  ((commands c context)
    "Operations offered by C for a desktop or machine. Evaluation never runs them."
    '())

  ((servers c)
    "MCP servers that come with this application."
    '())

  ((skills c)
    "Agent skills that come with this application."
    '())

  ((default c)
    "The unconfigured instance of this implementation, if supplied."
    #f)

  ((implementation c)
    "Program identity, independent of the name of a configured instance."
    (component-name c))

  ((provides c)
    "Desktop roles implemented inside this session, without external processes."
    '())

  ((session-type c)
    "Display protocol for a graphical login."
    'wayland)

  ((session c desktop)
    "The login session package C contributes to the machine, or #f."
    #f)

  ((gtk-settings c)
    "GTK settings contributed by C."
    '())

  ((usage c desktop)
    "The usage reader for this agent, or #f."
    #f)

  ((ask c)
    "How to invoke C with a prompt."
    (component-launch c))

  ((trait c trait desktop)
    "A mode-effect for TRAIT, a legacy enter/leave pair, or #f."
    #f)

  ((pam c)
    "PAM service names C authenticates through."
    '())

  ((launch c)
    "The command that starts C in a live session."
    (symbol->string (component-implementation c)))

  ((command c)
    "C as a command for another program to invoke -- $EDITOR, fuzzel's terminal.
Defaults to the launch command; editors that need a terminal frame differ."
    (component-launch c))

  ((exec-flag c)
    "The flag that makes C run a given command instead of a shell.  Terminals
answer this; nothing else does."
    #f)

  ((autostart c desktop)
    "The command to spawn when the session starts, or #f for on-demand programs.
Takes the desktop because a startup line may name another role -- the idle
watcher has to know what locks the session."
    #f)

  ((reload c)
    "The command that makes C re-read its config, or #f."
    #f)

  ((retint c desktop)
    "Command to apply a theme change to the running program, or #f."
    (component-reload c))

  ((packages c)
    "Guix package specifications or objects to install for C.  Programs that come
from a service extension or a working tree answer '()."
    (list (symbol->string (component-implementation c))))

  ((config-files c desktop)
    "home-xdg-configuration-files entries for C, generated from DESKTOP."
    '())

  ((home-files c desktop)
    "Files C installs relative to the home directory."
    '())

  ((etc-files c desktop)
    "Files C contributes to the operating system under /etc."
    '())

  ((install-services c desktop)
    "Services that install C even when another program is primary."
    '())

  ((services c desktop)
    "Home services C contributes once, independent of graphical startup."
    '())

  ((xdg-name c)
    "C's XDG_CURRENT_DESKTOP value."
    (symbol->string (component-implementation c)))

  ((gtk-css c)
    "A GTK3 rule C needs for its own widgets, or #f.  Lets a program carry its
own quirk instead of the toolkit knowing every program's widget names."
    #f)

  ((gtk-import c)
    "A stylesheet next to gtk.css that C keeps up to date, or #f."
    #f)

  ((quit c)
    "The command that ends the session, or #f.  Compositors answer this."
    #f)

  ((layers c)
    "The wayland layer-shell surfaces C puts on screen, so the compositor can
give them blur and corners without knowing which program owns them.  Each is
(NAMESPACE (layer . L) (radius . R) (blur? . B)); layer and blur? optional."
    '())

  ((environment c)
    "Environment variables C puts in every login shell.  Only a primary is
asked, so an alternative editor never becomes $EDITOR."
    '())

  ((bindings c desktop)
    "Key and action pairs generated for this session."
    '())

  ((uses c desktop)
    "Role, location, invocation and optional command name for each action used by C."
    '()))

(define (action-command actions role)
  "Command for ROLE in a component's declared actions, or #f if absent."
  (and=> (assq role actions) third))

;;; Role defaults. A bar, a notifier, an idle watcher and a wallpaper are part
;;; of the session and come up with it; a terminal, picker, editor or lock is
;;; invoked on demand.
(define-method (component-autostart (c <bar>) d)       (component-launch c))
(define-method (component-autostart (c <notifier>) d)  (component-launch c))
(define-method (component-autostart (c <idle>) d)      (component-launch c))
(define-method (component-autostart (c <wallpaper>) d) (component-launch c))

;;; What a role tells the shell. The compositor's hints are wayland's, not any
;;; one program's. The session identity (XDG_CURRENT_DESKTOP, XDG_SESSION_TYPE)
;;; is not here: whatever starts the session owns it.
(define %wayland-environment
  '(("RTC_USE_PIPEWIRE" . "true")
    ("SDL_VIDEODRIVER" . "wayland")
    ("MOZ_ENABLE_WAYLAND" . "1")
    ("CLUTTER_BACKEND" . "wayland")
    ("ELM_ENGINE" . "wayland_egl")
    ("ECORE_EVAS_ENGINE" . "wayland-egl")
    ("QT_QPA_PLATFORM" . "wayland-egl")
    ("_JAVA_AWT_WM_NONREPARENTING" . "1")))

(define-method (component-environment (c <session>)) %wayland-environment)
(define-method (component-environment (c <terminal>))
  `(("TERMINAL" . ,(component-launch c))))
(define-method (component-environment (c <editor>))
  `(("EDITOR" . ,(component-command c))
    ("VISUAL" . ,(component-command c))))

;;; A toolkit is not a program: it skins other applications and nothing else.
(define-method (component-packages (c <toolkit>)) '())
(define-method (component-launch   (c <toolkit>)) #f)


(define-method (component-packages (app <system-application>))
  ;; A system service usually provides its own executable.
  '())

(define-syntax define-component
  (lambda (x)
    (define (question-id q)
      (datum->syntax #'here (symbol-append 'component- q)))
    (define (method class clause)
      (syntax-case clause ()
        ((q (self arg ...) body ...)
         (let* ((name (syntax->datum #'q))
                (arity (assq-ref %question-arity name))
                (given (+ 1 (length #'(arg ...)))))
           (unless arity
             (syntax-violation 'define-component "no such question" clause #'q))
           (unless (= arity given)
             (syntax-violation 'define-component
                               (format #f "~a takes ~a arguments, given ~a"
                                       name arity given)
                               clause))
           #`(define-method (#,(question-id name) (self #,class) arg ...) body ...)))
        (_ (syntax-violation 'define-component "a clause is (question (self ...) body ...)" clause))))
    (define (check-duplicates clauses)
      (let loop ((seen '()) (cs clauses))
        (unless (null? cs)
          (let ((q (syntax-case (car cs) () ((q . _) (syntax->datum #'q)))))
            (when (memq q seen)
              (syntax-violation 'define-component "question answered twice" (car cs)))
            (loop (cons q seen) (cdr cs))))))
    (syntax-case x ()
      ((_ var role rest ...)
       (let loop ((rest #'(rest ...)) (name #f) (slots #'()))
         (syntax-case rest ()
           ((#:name n more ...) (loop #'(more ...) #'n slots))
           ((#:slots (s ...) more ...) (loop #'(more ...) name #'(s ...)))
           ((clause ...)
            (let ((class (datum->syntax #'var (symbol-append '< (syntax->datum #'var) '>)))
                  (clauses #'(clause ...)))
              (check-duplicates clauses)
              #`(begin
                  (define-class #,class (role)
                    (name #:init-keyword #:name #:getter component-name #:init-value #,(or name #''var))
                    #,@slots)
                  (define-method (component-implementation (c #,class)) #,(or name #''var))
                  (define var (make #,class))
                  (define-method (component-default (c #,class)) var)
                  #,@(map (lambda (c) (method class c)) clauses))))))))))
