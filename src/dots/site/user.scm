(define-module (dots site user)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module ((gnu packages) #:select (specifications->packages))
  #:use-module (gnu system shadow)
  #:use-module (gnu home)
  #:use-module (dots component shell base)
  #:use-module (dots component shell bash)
  #:use-module (dots component)
  #:use-module (dots component import)
  #:use-module (dots desktop profile base)
  #:use-module (dots desktop)
  #:use-module (dots build desktop)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:export (user user-dots user-remaps <user>
            user-name
            user-primary-group
            user-groups
            user-comment
            user-shell
            user-home-directory
            user-packages user-package-groups package-group group-packages resolve-packages
            user-services
            user-desktop user-components
            user-shells
            user-environment
            user->account
            user->home))

(define-class <user> ()
  (name #:init-keyword #:name #:getter user-name)
  (remaps #:init-keyword #:remaps #:init-value '() #:getter user-remaps)
  (agent-tools #:init-keyword #:agent-tools #:init-value #f #:getter user-agent-tools)
  (additions #:init-keyword #:additions #:init-value #f #:getter additions)
  (desktop #:init-keyword #:desktop #:init-value #f #:getter desk)
  (root #:init-keyword #:root #:init-value #f #:getter file-root)
  (programs #:init-keyword #:programs #:init-value #f #:getter programs)
  (config-files #:init-keyword #:config-files #:init-value '() #:getter user-config-files)
  (packages #:init-keyword #:packages #:init-value '() #:getter extra-packages)
  (services #:init-keyword #:services #:init-value '() #:getter extra-services))

(define-generic user-primary-group)
(define-generic user-groups)
(define-generic user-comment)
(define-generic user-shell)
(define-generic user-home-directory)
(define (resolve-packages packages)
  "Resolve specifications and coalesce equivalent requests for the default output."
  (delete-duplicates
   (map (lambda (p)
          (if (and (pair? p) (equal? (cdr p) '("out"))) (car p) p))
        (append (remove string? packages)
                (specifications->packages (filter string? packages))))))

(define (package-group name packages)
  "Keep the intent of independent package requests available for inspection."
  (unless (and (symbol? name) (list? packages)) (error "invalid package group" name))
  (cons name (resolve-packages packages)))

(define (group-packages groups)
  (delete-duplicates (append-map cdr groups)))

(define-generic user-package-groups)
(define-method (user-package-groups (u <user>) m)
  "Group Home packages by the reason they were requested."
  '())
(define-generic user-packages)
(define-generic user-services)
(define-generic user-desktop)
(define-generic user-components)
(define-generic user-shells)
(define-generic user-environment)

;;; Everything a user is asked takes the machine, so one user can differ
;;; across the machines that carry it -- dispatch on (user, machine).
(define-method (user-primary-group  (u <user>) m)
  "Name the account's primary group."
  "users")
(define-method (user-groups         (u <user>) m)
  "Return supplementary groups for the login account on M."
  '())
(define-method (user-comment        (u <user>) m)
  "Return the comment field for the login account."
  "")
(define-method (user-shell          (u <user>) m)
  "Return the executable used as the login shell."
  (shell-program (car (resolve user-shells u m))))
(define-method (user-home-directory (u <user>) m)
  "Return the absolute path shared by the account and Guix Home."
  (string-append "/home/" (user-name u)))
(define-method (user-shells         (u <user>) m)
  "Return configured shells in preference order. The first supplies the login shell."
  (list bash))

(define (user->account u m)
  (user-account
   (name (user-name u))
   (comment (user-comment u m))
   (group (user-primary-group u m))
   (home-directory (resolve user-home-directory u m))
   (supplementary-groups (resolve user-groups u m))
   (shell (user-shell u m))))

(define (user->home u m)
  (home-environment
   (packages (resolve user-packages u m))
   (services (append (environment-services (resolve user-environment u m)
                                           (resolve user-shells u m))
                     (resolve user-services u m)))))

(define (with-assets d root)
  (and d (desktop (inherit d) (assets (or root (desktop-assets d))))))

(define (user-additions applications agents models servers skills sources)
  (unless (every list? (list applications agents models servers skills))
    (error "expected lists of user components"))
  (and (any pair? (list applications agents models servers skills))
       (home-components applications agents models servers skills sources)))

;; Preserve the call site for inspection while retaining a first-class
;; procedure for apply and higher-order callers.
(define-syntax user
  (lambda (stx)
    (syntax-case stx ()
      ((_ arg ...)
       (let* ((loc (or (syntax-source stx) '()))
              (file (declaration-file (assq-ref loc 'filename)))
              (line (assq-ref loc 'line)))
         (with-syntax ((source (datum->syntax stx (list 'user file (and line (1+ line))))))
           #'(%user #:source 'source arg ...))))
      (id (identifier? #'id) #'%user))))

(define* (%user #:key (class <user>) name dots desktop (programs #f) (config-files '())
               (applications '()) (agents '()) (models '()) (mcp-servers '()) (skills '())
               (packages '()) (services '()) (remaps '()) agent-tools source #:rest args)
  "Declare NAME. PROGRAMS pins imported directories. With a desktop and no
explicit list, discover the same registered inputs as a files-only user."
  (check-keywords args)
  (unless (and (string? name) (not (string-null? name))) (error "user needs #:name"))
  (when (and desktop (not (desktop? desktop))) (error "invalid desktop" desktop))
  (unless (or (not programs)
              (and (list? programs)
                   (every (lambda (c) (is-a? c <component>)) programs)))
    (error "#:programs expects component values, e.g. (list emacs vim)" programs))
  (when (and programs
             (not (= (length programs) (length (delete-duplicates (map component-name programs))))))
    (error "duplicate program name" (map component-name programs)))
  (when (and (not dots) (pair? programs)) (error "#:programs requires #:dots"))
  (let ((root (and dots (canonicalize-path
                         (if (absolute-file-name? dots) dots
                             (string-append (or (site-root) (getcwd)) "/" dots))))))
    (unless (and (is-a? class <class>) (memq <user> (class-precedence-list class)))
      (error "expected <user> subclass" class))
    (make class #:name name #:desktop desktop #:root root #:remaps remaps #:agent-tools agent-tools
          #:additions (user-additions applications agents models mcp-servers skills
                                    (if source
                                        (map (lambda (x) (cons x source))
                                             (append applications agents models mcp-servers skills))
                                        '()))
          #:programs programs #:config-files config-files
          #:packages packages #:services services)))

(define-generic user-dots)
(define-method (user-dots (u <user>) m)
  "Return the root directory of this account's configuration inputs, or #f."
  (file-root u))
(define-method (user-desktop (u <user>) m)
  "Return the declared desktop with its asset root, or #f for a headless Home."
  (with-assets (desk u) (resolve user-dots u m)))

(define-method (user-components (u <user>) m)
  "Compose the programs and agent resources of this user on M."
  (let* ((base (compose-home (resolve user-desktop u m) (additions u) (resolve user-dots u m)))
         (tools (user-agent-tools u))
         (d (if tools (tools base m) base)))
    ;; Validate after merging sources, so agents can name a site-provided tool.
    (when d
      (for-each (lambda (client)
                  (agent-servers client d)
                  (agent-skills client d)
                  (agent-models client d))
                (desktop-agents d)))
    d))

(define-method (user-file-plans (u <user>) m)
  (let* ((root (resolve user-dots u m))
         (d (resolve user-components u m))
         (selected (if d (desktop-all d) '()))
         (imports (if root (or (programs u) (discover-programs root selected)) '()))
         (files (if (and (file-root u) (not root)) '()
                    (explicit-files root (user-config-files u)))))
    (define (plan c)
      (let* ((name (component-name c))
             (active (find (lambda (other) (eq? name (component-name other))) selected)))
        (when (and active (not (eq? active c)))
          (error "use the same component instance for import and desktop" name))
        (list name (if active '() (component-packages c)) (component-files root c))))
    (validate-plans d (append (map plan imports)
                              (if (null? files) '() (list (list 'config '() files)))))))

(define-method (user-packages (u <user>) m)
  "Return package requests contributed to this Home on M."
  (let ((d (resolve user-components u m))
        (specs (append-map second (resolve user-file-plans u m))))
    (resolve-packages
     (append (group-packages (resolve user-package-groups u m)) (extra-packages u) (if d (desktop-packages d) '()) specs))))

(define-method (user-services (u <user>) m)
  "Return Guix Home services, including file imports and Shepherd definitions."
  (let* ((d (resolve user-components u m))
         (files (imported-config-files (resolve user-dots u m) (resolve user-file-plans u m))))
    (append
     (cond (d (desktop-home-services d (resolve user-home-directory u m) #:extra-config files))
           ((pair? files) (list (service home-xdg-configuration-files-service-type files)))
           (else '()))
     (profile-services d (user-remaps u))
     (extra-services u))))

(define-method (user-environment (u <user>) m)
  "Return the shell environment for this account on M."
  (let ((d (resolve user-components u m)))
    (environment (paths '("$HOME/.local/bin"))
                 (variables (if d (desktop-environment d) '()))
                 (login (if d (desktop-login-script d) "")))))
