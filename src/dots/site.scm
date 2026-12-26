;;; A site is an inventory. Environment selection belongs at the entry point.
(define-module (dots site)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:use-module ((gnu machine) #:prefix guix:)
  #:use-module ((gnu machine ssh) #:select (managed-host-environment-type))
  #:use-module (dots site machine)
  #:use-module (dots site user)
  #:re-export (site-root check-keywords)
  #:export (site site? site-machines site-users load-site framework-root site-expression site-load-dirs
            current-hostname machine-named deploy-targets
            select-machine select-user select-system))

(define-record-type <site>
  (%site machines)
  site?
  (machines site-machines))

(define (validate-names names where)
  (let loop ((names names) (seen '()))
    (unless (null? names)
      (let ((n (car names)))
        (unless (and (string? n) (not (string-null? n)))
          (error "missing name" where))
        (when (member n seen) (error "duplicate name" n where))
        (loop (cdr names) (cons n seen))))))

(define* (site #:key machines #:rest args)
  "Validate a nonempty inventory. Logins must be unique within each host."
  (check-keywords args)
  (unless (and (list? machines) (pair? machines)
               (every (lambda (m) (is-a? m <machine>)) machines))
    (error "site requires a nonempty #:machines list" machines))
  (validate-names (map machine-host-name machines) 'site)
  (for-each (lambda (m)
              (validate-names (map user-name (machine-users m)) (machine-host-name m)))
            machines)
  (%site machines))

(define (site-users s)
  "The same user object can have a home on several machines."
  (delete-duplicates (append-map machine-users (site-machines s)) eq?))

(define (site-load-dirs)
  "Return explicit development directories. An empty path adds no directories."
  (map canonicalize-path
       (remove string-null? (or (parse-path (getenv "DOTS_LOAD_PATH")) '()))))

(define (framework-root)
  "Locate the framework through the loaded channel or checkout."
  (dirname (dirname (dirname (canonicalize-path (search-path %load-path "dots/site.scm"))))))

(define* (load-site #:optional file)
  "Read a site in its own module. Only the entry file is evaluated implicitly."
  (let ((entry (canonicalize-path
                (or file (string-append (or (getenv "DOTS_SITE") (getcwd)) "/site.scm")))))
    (parameterize ((site-root (dirname entry)))
      (save-module-excursion
       (lambda ()
         (set-current-module (make-fresh-user-module))
         ;; Ordinary imports may reference sibling modules, even when the
         ;; caller is in another directory. Keep Guix and dots first.
         (let ((paths %load-path))
           (dynamic-wind
             (lambda () (set! %load-path (append paths (list (dirname entry)))))
             (lambda ()
               (let ((s (primitive-load entry)))
                 (unless (site? s) (error "expected a site as the last expression" entry))
                 s))
             (lambda () (set! %load-path paths)))))))))

(define (site-expression target)
  "Guix -e expression for TARGET. The site path stays in the environment."
  (let ((select (case target
                  ((home update-home) 'select-home)
                  ((vm) 'site-vm)
                  ((system update-system) 'select-system)
                  ((fleet) 'deploy-targets)
                  (else (error "unknown site target" target)))))
    (object->string `((@ (dots) ,select) ((@ (dots) load-site))
                       ,@(if (memq target '(update-home update-system))
                             '(#:host ((@ (dots site) current-hostname))) '())
                       ,@(if (eq? target 'update-home)
                             '(#:user (or (getenv "DOTS_USER") (getenv "USER"))
                               #:check-existing? #t) '())))))

(define (inventory s) (if (site? s) (site-machines s) s))

(define (current-hostname)
  (or (getenv "DOTS_HOSTNAME") (gethostname)))

(define (machine-named s name)
  (find (lambda (m) (string=? (machine-host-name m) name)) (inventory s)))

(define* (select-machine s #:key (host (getenv "DOTS_HOSTNAME")) #:rest args)
  (check-keywords args)
  (let ((machines (inventory s)))
    (if (and (not host) (= 1 (length machines)))
        (car machines)
        (let ((target (or host (current-hostname))))
          (or (machine-named s target) (error "no machine defined for host" target))))))

(define* (select-user s #:key (host (getenv "DOTS_HOSTNAME"))
                      (user (getenv "DOTS_USER")) #:rest args)
  (check-keywords args)
  (let* ((m (select-machine s #:host host))
         (members (machine-users m))
         (login (or user (getenv "USER"))))
    (if (and (not user) (= 1 (length members)))
        (car members)
        (or (find (lambda (u) (equal? (user-name u) login)) members)
            (error "no user" login "on" (machine-host-name m))))))

(define* (select-system s #:key (host (getenv "DOTS_HOSTNAME")) #:rest args)
  (check-keywords args)
  (with-resolution (resolve machine->operating-system (select-machine s #:host host))))

(define (deploy-targets s)
  (map (lambda (m)
         (guix:machine
          (operating-system (machine->operating-system m))
          (environment managed-host-environment-type)
          (configuration (machine-ssh m))))
       (filter machine-address (inventory s))))
