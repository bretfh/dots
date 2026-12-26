;;; The command and MCP load the same site.scm for all Guix targets.
(define-module (dots tools cli)
  #:use-module (ice-9 match)
  #:use-module (ice-9 format)
  #:use-module (ice-9 regex)
  #:use-module (ice-9 popen)
  #:use-module (ice-9 rdelim)
  #:use-module (srfi srfi-1)
  #:use-module ((dots) #:select (server-examples user default-desktop desktop-session))
  #:use-module (dots site)
  #:use-module (dots site machine)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots tools methods)
  #:use-module (dots component)
  #:use-module (dots component import)
  #:use-module (dots tools inspect)
  #:use-module (dots tools commands)
  #:export (main))

(define usage
  "dots init --user LOGIN --host HOST [--from DIRECTORY] [--desktop] [--preview]
  --from     Import selected files from DIRECTORY relative to the site or absolute.
  --desktop  Start with the default desktop, optionally with imported files.
  --preview  Print the proposed site.scm without creating files or directories.
dots applications                 Preview server applications and their declarations
dots init --server NAME --host HOST [--preview]
dots --generation STORE-PATH commands | explain NAME | describe NAME | why PACKAGE
dots commands [--json]             Show commands, bindings and availability by session
dots explain NAME | describe NAME | why PACKAGE [--json]
dots build home [--user LOGIN] [--host HOST]
dots build system [--host HOST]
dots build vm [--example | --host HOST [--user LOGIN]] [--root FILE] [--run [--serial]]
  --example  Use the bundled laptop and ada, ignoring site selection.
  --run      Boot the built VM with a graphical display and serial console.
  --serial   Use a headless display. Log in as root on the serial console.
dots container -- COMMAND [ARG ...]
dots update-home
dots mcp
Use --site DIRECTORY to override DOTS_SITE or the current directory.
Only init with --site can create a new site directory.
")

(define (join root path) (string-append root "/" path))

(define (create file text)
  (let ((port (open file (logior O_WRONLY O_CREAT O_EXCL) #o644)))
    (dynamic-wind (const #t) (lambda () (display text port))
                  (lambda () (close-port port)))))

(define (applications)
  (for-each
   (match-lambda
     ((form . app)
      (let* ((host (machine #:host "example" #:class <guest> #:applications (list app)))
             (entry (system-application-topic app host)))
        (format #t "~s~%  ~a~%" form (assq-ref entry 'description))
        (for-each
         (lambda (key)
           (format #t "  ~a  ~a~%" key
                   (string-join (vector->list (assq-ref entry key)) ", ")))
         '(packages services operations)))
      (newline)))
   (server-examples))
  0)

(define (valid-host? host)
  (and host (string-match "^[a-zA-Z0-9][a-zA-Z0-9.-]*$" host)))

(define (server-source host name)
  (unless (valid-host? host) (error "init --server requires a valid --host"))
  (let ((entry (find (lambda (e) (string=? name (symbol->string (component-name (cdr e)))))
                     (server-examples))))
    (unless entry (error "unknown server application, see dots applications" name))
    (format (current-error-port) "~a~%" (component-description (cdr entry)))
    (format #f "(use-modules (dots))

(site #:machines
      (list (machine #:host ~s #:class <guest>
                     #:applications (list ~s))))
" host (car entry))))

(define (home-source root from login host desktop?)
  (unless (and (or from desktop?) login
               (string-match "^[a-z_][a-z0-9_-]*$" login) (valid-host? host))
    (error "init requires --user LOGIN --host HOST and --from DIRECTORY or --desktop"))
  (let* ((dir (and from (canonicalize-path
                         (if (absolute-file-name? from) from (join root from)))))
         (source (cond ((not dir) #f)
                       ((string=? root dir) ".")
                       ((string-prefix? (join root "") dir)
                        (substring dir (1+ (string-length root))))
                       (else dir)))
         (programs (and dir (discover-programs dir)))
         (owner (user #:name login #:desktop (and desktop? default-desktop)
                      #:dots dir #:programs programs))
         (target (machine #:host host #:users (list owner)))
         (plans (user-file-plans owner target))
         (out (current-error-port)))
    (when desktop?
      (format out "Desktop  default-desktop (~a)~%"
              (component-name (desktop-session default-desktop))))
    (when dir
      (format out "Inputs   ~a~%Path     ~s (~a)~%" dir source
              (if (absolute-file-name? source) "absolute, outside site" "relative to site"))
      (when (null? programs)
        (display "No recognized program directories. No files will be imported.\n" out))
      (for-each
       (lambda (c)
         (format out "  ~a packages ~a~%" (component-name c)
                 (string-join (filter-map package-label (component-packages c)) ", ")))
       programs)
      (report-imports dir plans))
    (format #f "(use-modules (dots))

(define owner
  (user #:name ~s~a~a))

(site #:machines (list (machine #:host ~s #:users (list owner))))
" login (if desktop? " #:desktop default-desktop" "")
       (if dir (format #f " #:dots ~s #:programs ~s"
                       source (cons 'list (map component-name programs))) "")
       host)))

(define (site-directory path create?)
  ;; Resolve the parent of a proposed directory without creating it on preview.
  (when (string-null? path) (error "expected a site directory"))
  (cond ((and (file-exists? path) (file-is-directory? path)) (canonicalize-path path))
        ((false-if-exception (lstat path)) (error "expected a site directory" path))
        (create? (join (canonicalize-path (dirname path)) (basename path)))
        (else (error "site directory does not exist" path))))

(define (initialize root opts)
  (define file (join root "site.scm"))
  (define host (assoc-ref opts "--host"))
  (define server (assoc-ref opts "--server"))
  (define desktop? (assoc-ref opts "--desktop"))
  (define from (assoc-ref opts "--from"))
  (define login (assoc-ref opts "--user"))
  (when (and from (string-null? from)) (error "expected an input directory"))
  (when (and server (or login from desktop?))
    (error "use --server only with init --host HOST"))
  (when (and (file-exists? (join root "src/dots.scm"))
             (file-exists? (join root "bin/dots")))
    (error "choose a separate site directory with --site" root))
  (when (false-if-exception (lstat file)) (error "refusing to overwrite" file))
  (format (current-error-port) "Site     ~a~%" file)
  (let ((text (if server (server-source host server)
                  (home-source root from login host desktop?))))
    (if (assoc-ref opts "--preview")
        (display text)
        (begin
          (unless (file-exists? root) (mkdir root))
          (create file text)
          (format #t "Created ~a. Review it before building.~%" file))))
  0)

(define (options args)
  (let loop ((args args) (opts '()) (rest '()))
    (match args
      (() (values opts (reverse rest)))
      (((and key (or "--example" "--run" "--serial" "--preview" "--desktop")) . tail)
       (when (assoc key opts) (error "repeated option" key))
       (loop tail (acons key #t opts) rest))
      (((and key (or "--site" "--server" "--from" "--host" "--user" "--root" "--generation")) value . tail)
       (when (or (assoc key opts) (string-prefix? "--" value))
         (error "invalid or repeated option" key))
       (loop tail (acons key value opts) rest))
      ((arg . tail) (loop tail opts (cons arg rest))))))

(define (inspect root args)
  (let* ((machines (site-machines (load-site (join root "site.scm"))))
         (m (pick-machine machines #f))
         (u (and (or (getenv "DOTS_USER") (pair? (machine-users m))) (pick-user m #f))))
    (run-dots (if u (explanation-index u m) (machine-index m)) args "checkout")))

(define (boot-vm args serial?)
  ;; Guix emits a runnable script on stdout and build progress on stderr.
  (let* ((port (apply open-pipe* OPEN_READ "guix" args))
         (launcher (read-line port))
         (status (close-pipe port)))
    (unless (zero? status) (exit (or (status:exit-val status) 1)))
    (unless (and (string? launcher) (absolute-file-name? launcher)
                 (access? launcher X_OK))
      (error "guix system vm did not return a launcher" launcher))
    (format (current-error-port) "Booting ~a. Log in as root on the serial console.~%" launcher)
    (execl launcher launcher "-m" "8192" "-smp" "4" "-nic" "none"
           "-vga" "none" "-device" "virtio-vga-gl" "-display"
           (if serial? "egl-headless" "gtk,gl=on")
           "-monitor" "none" "-serial" "stdio" "-no-reboot")))

(define (main framework dirs args)
  (define-values (opts command)
    (match args
      (("container" "--" . _) (values '() args))
      (_ (options args))))
  (define example? (assoc-ref opts "--example"))
  (define run? (assoc-ref opts "--run"))
  (define serial? (assoc-ref opts "--serial"))
  (define destination (assoc-ref opts "--site"))
  (define init? (equal? command '("init")))
  (define generation (assoc-ref opts "--generation"))
  (define root
    (cond (generation #f)
          (example? (join framework "examples"))
          ((member command '(("applications") ("help") ("--help") ())) #f)
          (else (site-directory (or destination (getenv "DOTS_SITE") (getcwd))
                                (and init? destination)))))
  (define paths (append-map (lambda (dir) (list "-L" dir))
                            (cons (join framework "src") dirs)))
  (define (home action . rest)
    (setenv "DOTS_SITE" root)
    (apply execlp "guix" "guix" "home"
           (append paths
                   (list action "-e" (site-expression
                                       (if (string=? action "reconfigure") 'update-home 'home)))
                   rest)))
  (define host (assoc-ref opts "--host"))
  (define login (assoc-ref opts "--user"))
  (define pin (assoc-ref opts "--root"))
  (when (and generation
             (or (> (length opts) 1) (null? command)
                 (not (member (car command) '("commands" "intents" "explain" "describe" "why")))))
    (error "--generation takes one store path and an inspection command"))
  (when (and (or pin example? run? serial?) (not (equal? command '("build" "vm"))))
    (error "--root, --example, --run and --serial are for build vm"))
  (when (and serial? (not run?)) (error "--serial requires --run"))
  (when example?
    (when (or host login destination) (error "--example selects its own site, host and user"))
    (setenv "DOTS_HOSTNAME" "laptop")
    (setenv "DOTS_USER" "ada"))
  (unless init?
    (for-each (lambda (flag)
                (when (assoc flag opts) (error "option only valid for init" flag)))
              '("--server" "--from" "--desktop" "--preview")))
  (when (and root destination) (setenv "DOTS_SITE" root))
  (when host (setenv "DOTS_HOSTNAME" host))
  (when login (setenv "DOTS_USER" login))
  (match command
    (("applications") (applications))
    (("init") (initialize root opts))
    (("build" "home") (home "build"))
    (("build" "system")
     (setenv "DOTS_SITE" root)
     (apply execlp "guix" "guix" "system"
            (append paths (list "build" "-e" (site-expression 'system)))))
    (("build" "vm")
     (setenv "DOTS_SITE" root)
     (let ((args (append '("system") paths
                         (list "vm" "--image-size=256MiB" "--no-graphic"
                               "-e" (site-expression 'vm))
                         (if pin (list (string-append "--root=" pin)) '()))))
       (if run? (boot-vm args serial?) (apply execlp "guix" "guix" args))))
    ;; Guix runs the joined command in the container's login shell.
    (("container" "--" program . rest)
     (home "container" "--" (string-join (map shell-word (cons program rest)))))
    (("update-home") (home "reconfigure"))
    (("mcp")
     (apply execlp "guix" "guix" "repl" "--" (join framework "mcp/server.scm")
            framework "--site" root dirs))
    (((or "explain" "describe" "why" "commands" "intents") . _)
     (if generation (run-dots (generation-index generation) command "home")
         (inspect root command)))
    ((or () ("help") ("--help")) (display usage) 0)
    (_ (display usage (current-error-port)) 2)))
