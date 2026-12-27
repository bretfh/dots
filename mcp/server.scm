(use-modules (json)
             (guix profiles)
             (srfi srfi-1)
             (ice-9 match)
             (ice-9 popen)
             (ice-9 rdelim)
             (ice-9 textual-ports)
             (ice-9 ftw))

(define-values (root site load-dirs)
  (match (command-line)
    ((_ root "--site" dir . dirs) (values root (canonicalize-path dir) dirs))))

(add-to-load-path (string-append root "/src"))
(setenv "DOTS_LOAD_PATH" (string-join load-dirs ":"))

(define (load-flags)
  (append-map (lambda (d) (list "-L" d)) (cons (string-append root "/src") load-dirs)))

(define (home-target)
  (list "-e" ((@ (dots site) site-expression) 'home)))

(define (run timeout argv)
  (let* ((port (apply open-pipe* OPEN_READ "timeout" (number->string timeout)
                      "sh" "-c" "exec \"$@\" 2>&1" "sh" argv))
         (output (string-filter (lambda (c) (or (char=? c #\newline)
                                               (char>=? c #\space)))
                                (get-string-all port)))
         (status (status:exit-val (close-pipe port))))
    (values status output)))

(define (tail-lines text n)
  (let ((lines (filter (negate string-null?) (string-split text #\newline))))
    (string-join (take-right lines (min n (length lines))) "\n")))

(define (temp-path)
  (let* ((port (mkstemp! (string-copy "/tmp/dots-mcp-XXXXXX")))
         (path (port-filename port)))
    (close-port port)
    path))

(define (query tool args)
  (let ((out (temp-path)))
    (call-with-values
        (lambda ()
          (run 900 (append (list "guix" "repl") (load-flags)
                           (list (string-append root "/mcp/query.scm")
                                 site tool (scm->json-string args) out))))
      (lambda (status output)
        (let ((text (and (zero? status) (file-exists? out)
                         (call-with-input-file out get-string-all))))
          (when (file-exists? out) (delete-file out))
          (cond ((or (not text) (string-null? text)) (values #t (tail-lines output 40)))
                ((string-prefix? "{\n  \"error\"" text)
                 (values #t (assoc-ref (json-string->scm text) "error")))
                (else (values #f text))))))))

(define (arg args key default)
  (let ((v (assoc-ref args key)))
    (if (or (not v) (eq? v 'null)) default v)))

(define (store-path-line text)
  (find (lambda (l) (string-prefix? "/gnu/store/" l))
        (reverse (string-split text #\newline))))

(define (home-command args action)
  (define (selector key variable)
    (let ((value (arg args key #f)))
      (if value (list (string-append variable "=" value)) '())))
  (append (list "env" (string-append "DOTS_SITE=" site)) (selector "machine" "DOTS_HOSTNAME")
          (selector "user" "DOTS_USER")
          (list "guix" "home") (load-flags) (list action) (home-target)))

(define (build args)
  (let ((dry? (arg args "dry_run" #f)))
    (call-with-values
        (lambda ()
          (run (arg args "timeout" 1800)
               (append (home-command args "build")
                       (if dry? '("--dry-run") '()))))
      (lambda (status output)
        (cond ((not (zero? status))
               (values #t (scm->json-string
                           `((status . ,status) (log . ,(tail-lines output 40)))
                           #:pretty #t)))
              (dry? (values #f (tail-lines output 200)))
              (else (values #f (scm->json-string
                                `((generation . ,(store-path-line output)))
                                #:pretty #t))))))))

(define (tree dir)
  (let walk ((rel "") (acc '()))
    (let ((here (if (string-null? rel) dir (string-append dir "/" rel))))
      (fold (lambda (name acc)
              (let* ((r (if (string-null? rel) name (string-append rel "/" name)))
                     (p (string-append dir "/" r))
                     (st (lstat p)))
                (case (stat:type st)
                  ((symlink) (cons (cons r (readlink p)) acc))
                  ((directory) (walk r acc))
                  (else (cons (cons r "file") acc)))))
            acc
            (or (scandir here (lambda (n) (not (member n '("." ".."))))) '())))))

(define (manifest-identities generation)
  ;; Guix can encode a direct entry as a reference to a propagated input.
  (let ((profile (string-append generation "/profile")))
    (if (file-exists? (string-append profile "/manifest"))
        (map (lambda (entry)
               (cons (string-append (manifest-entry-name entry) ":"
                                    (manifest-entry-output entry))
                     (cons (manifest-entry-version entry) (manifest-entry-item entry))))
             (manifest-entries (profile-manifest profile)))
        '())))

(define (small-text? p)
  (and (file-exists? p)
       (eq? (stat:type (stat p)) 'regular)
       (< (stat:size (stat p)) 65536)))

(define (unified a b)
  (call-with-values (lambda () (run 30 (list "diff" "-u" a b)))
    (lambda (status output) output)))

(define (alist-diff old new)
  (let ((keys (delete-duplicates (append (map car old) (map car new)))))
    (filter-map (lambda (k)
                  (let ((o (assoc-ref old k)) (n (assoc-ref new k)))
                    (and (not (equal? o n)) (list k o n))))
                (sort keys string<?))))

;; Guix generations expose activation, environment, first-login, profile,
;; files and provenance as root links. Preserve unknown future outputs too.
(define (root-outputs root)
  (map (lambda (name)
         (let ((path (string-append root "/" name)))
           (cons name (if (eq? 'symlink (stat:type (lstat path))) (readlink path) path))))
       (scandir root (lambda (name) (not (member name '("." "..")))))))

(define (diff args)
  (let ((generation (let ((g (arg args "generation" #f)))
                      (and g (file-exists? g) (canonicalize-path g))))
        (current (canonicalize-path (string-append (getenv "HOME") "/.guix-home"))))
    (cond ((not (and generation (string-prefix? "/gnu/store/" generation)
                     (file-exists? (string-append generation "/files"))))
           (values #t "generation must be a home generation store path from build"))
          (else
           (let ((files (alist-diff (tree (string-append current "/files"))
                                    (tree (string-append generation "/files"))))
                 (packages (alist-diff (manifest-identities current)
                                       (manifest-identities generation))))
             (values #f
                     (scm->json-string
                      `((current . ,current)
                        (generation . ,generation)
                        (outputs . ,(list->vector
                                     (map (match-lambda
                                            ((k o n) `((output . ,k) (from . ,(or o 'null))
                                                       (to . ,(or n 'null)))))
                                          (alist-diff (root-outputs current)
                                                      (root-outputs generation)))))
                        (files . ,(list->vector
                                   (map (match-lambda
                                          ((k o n)
                                           `((file . ,k)
                                             (change . ,(cond ((not o) "added")
                                                              ((not n) "removed")
                                                              (else "changed")))
                                             ,@(if (and o n (small-text? o) (small-text? n))
                                                   `((diff . ,(unified o n)))
                                                   '()))))
                                        files)))
                        (packages . ,(list->vector
                                      (map (match-lambda
                                             ((k o n) `((package . ,k)
                                                        (from . ,(if o (car o) 'null))
                                                        (to . ,(if n (car n) 'null))
                                                        (old-path . ,(if o (cdr o) 'null))
                                                        (new-path . ,(if n (cdr n) 'null)))))
                                           packages))))
                      #:pretty #t)))))))

(define (try args)
  (let ((command (arg args "command" #f)))
    (if (not command)
        (values #t "command is required")
        (call-with-values
            (lambda ()
              (run (arg args "timeout" 1800)
                   (append (home-command args "container")
                           (list "--" command))))
          (lambda (status output)
            (values (not (zero? status))
                    (scm->json-string `((status . ,status) (output . ,(tail-lines output 200)))
                                      #:pretty #t)))))))

(define (generations args)
  (call-with-values
      (lambda () (run 60 (list "guix" "home" "list-generations" (arg args "pattern" "1m"))))
    (lambda (status output) (values (not (zero? status)) output))))

(define (props . specs)
  `((type . "object")
    (properties . ,(map (match-lambda
                          ((name type description)
                           `(,name (type . ,type) (description . ,description))))
                        specs))))

(define (required schema . names)
  (append schema `((required . ,(list->vector names)))))

(define where
  '(("machine" "string" "host name; defaults to this machine")
    ("user" "string" "user name; defaults to the current user")))

(define command-target
  (cons '("generation" "string" "Optional Home store path from build, instead of machine and user")
        where))

(define tools
  `(("machines"
     "Every machine the config declares: host, class chain, users, which one this is."
     ,(props))
    ("desktop"
     "A user's desktop on a machine: selected components for every session, shared theme, mode traits and effects, MCP servers, skills, packages."
     ,(apply props where))
    ("commands"
     "Commands, bindings and availability by session in the checkout or a built Home."
     ,(apply props command-target))
    ("plan-command"
     "Validate a command and optional argument without running it. Use generation to plan against a built Home."
     ,(required (apply props (append command-target '(("name" "string" "command name")
                                            ("session" "string" "XDG session name")
                                            ("value" "string" "file or declared choice")))) "name"))
    ("snapshot"
     "Read a built Home without evaluating the site. Omit name for its commands."
     ,(required (props '("generation" "string" "Home store path from build")
                       '("name" "string" "Optional topic to explain")) "generation"))
    ("explain"
     "Trace a choice to its declaration, shortcuts, services and files, or look up a direct package owner, mode, class or question in the checkout."
     ,(required (apply props (append where '(("name" "string" "e.g. editor, emacs-pgtk, gaming, or ~/.config/niri/config.kdl")))) "name"))
    ("component"
     "One component (by name, e.g. niri, claude, or class, e.g. <niri>): class chain, which questions its classes answer, potential session-start and open-editor commands with selected methods, and the text of every file it generates for ~/.config, ~ and /etc."
     ,(required (apply props
                       (append where
                               '(("name" "string" "component name or class name")
                                 ("build" "boolean" "build generated files that are not plain text (default false)"))))
                "name"))
    ("question"
     "Discover component, desktop, machine and user generics. Supply a name to inspect specializers and docstrings, including methods defined by the site."
     ,(props '("name" "string" "e.g. component-autostart")))
    ("build"
     "guix home build of the config as it is on disk. Returns the generation store path; nothing is applied. dry_run lists what would be built or downloaded."
     ,(apply props (append where '(("dry_run" "boolean" "only report what would be built or substituted")
             ("timeout" "integer" "seconds, default 1800")))))
    ("diff"
     "Compare a built home generation with the active one: changed, added and removed files (with unified diffs for small text) package store identities and every changed generation output."
     ,(required (props '("generation" "string" "store path returned by build")) "generation"))
    ("try"
     "Run a shell command inside guix home container of the config on disk, isolated from the real home."
     ,(required (apply props (append where
                                    '(("command" "string" "shell command to run in the container")
                                      ("timeout" "integer" "seconds, default 1800"))))
                "command"))
    ("generations"
     "List home generations, the active one marked."
     ,(props '("pattern" "string" "guix generation pattern: 1m (default), 2w, 10..12")))))

(define (call name args)
  (match name
    ((or "machines" "desktop" "component" "question" "explain") (query name args))
    ((or "commands" "plan-command")
     (let ((generation (arg args "generation" #f)))
       (cond ((not generation) (query name args))
             ((or (arg args "machine" #f) (arg args "user" #f))
              (values #t "generation already selects a machine and user"))
             (else
              (let ((index ((@ (dots tools commands) generation-index) generation)))
                (values #f
                        (scm->json-string
                         (if (string=? name "commands")
                             ((@ (dots tools commands) command-report) index)
                             ((@ (dots tools commands) command-plan-report)
                              index (arg args "name" #f) (arg args "value" #f)
                              (arg args "session" #f))))))))))
    ("build" (build args))
    ("snapshot"
     (let ((index ((@ (dots tools commands) generation-index) (arg args "generation" #f)))
           (topic (arg args "name" #f)))
       (values #f (scm->json-string
                   (if topic ((@ (dots tools commands) explain-report) index topic)
                       ((@ (dots tools commands) command-report) index))))))
    ("diff" (diff args))
    ("try" (try args))
    ("generations" (generations args))
    (_ (values #t (string-append "unknown tool " name)))))

(define (reply id result)
  (display (scm->json-string `((jsonrpc . "2.0") (id . ,id) (result . ,result))))
  (newline)
  (force-output))

(define (fail id code message)
  (display (scm->json-string
            `((jsonrpc . "2.0") (id . ,id) (error (code . ,code) (message . ,message)))))
  (newline)
  (force-output))

(define (handle msg)
  (let ((id (assoc-ref msg "id"))
        (method (assoc-ref msg "method"))
        (params (or (assoc-ref msg "params") '())))
    (when id
      (match method
        ("initialize"
         (reply id `((protocolVersion . ,(arg params "protocolVersion" "2025-06-18"))
                     (capabilities (tools))
                     (serverInfo (name . "dots") (version . "0.1")))))
        ("ping" (reply id '()))
        ("tools/list"
         (reply id `((tools . ,(list->vector
                                (map (match-lambda
                                       ((name description schema)
                                        `((name . ,name)
                                          (description . ,description)
                                          (inputSchema . ,schema))))
                                     tools))))))
        ("tools/call"
         (call-with-values
             (lambda ()
               (catch #t
                 (lambda () (call (assoc-ref params "name") (arg params "arguments" '())))
                 (lambda (key . rest)
                   (values #t (format #f "~a ~s" key rest)))))
           (lambda (error? text)
             (reply id `((content . #(((type . "text") (text . ,text))))
                         (isError . ,error?))))))
        (_ (fail id -32601 (string-append "no method " method)))))))

(let loop ()
  (let ((line (read-line)))
    (unless (eof-object? line)
      (unless (string-null? (string-trim-both line))
        (catch #t
          (lambda () (handle (json-string->scm line)))
          (lambda (key . rest)
            (format (current-error-port) "dots-mcp: ~a ~s~%" key rest))))
      (loop))))
