;;; File plans contain paths only. The Home renderer and inspector use the
;;; same plan. Never add a dotfiles directory to Guile's module search path.
(define-module (dots component import)
  #:use-module (dots build resolution)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 ftw)
  #:use-module (ice-9 match)
  #:use-module (ice-9 regex)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (component-directory discover-programs config-inputs component-files explicit-files
            imported-config-files validate-targets generated-outputs validate-plans
            report-imports user-file-plans))

(define (safe-path path)
  (unless (and (string? path)
               (every (lambda (part) (not (member part '("" "." ".."))))
                      (string-split path #\/)))
    (error "expected a relative path without dot segments" path))
  path)

(define (join dir path) (string-append dir "/" path))

(define (entries root)
  (scandir root (lambda (name) (not (member name '("." ".." ".git"))))))

(define (import-catalog)
  ;; Resolve after loading the components, which use config-inputs below.
  (list (@ (dots component application development) common-lisp)
        (@ (dots desktop editor emacs) emacs)
        (@ (dots desktop editor vim) vim)
        (@ (dots desktop terminal wezterm) wezterm)))

(define* (discover-programs root #:optional (selected '()) #:key (catalog (import-catalog)))
  "Match declared instances first, then only the supported import catalog."
  (define candidates (append selected catalog))
  (filter-map
   (lambda (name)
     (let ((c (find (lambda (c) (string=? name (component-directory c))) candidates)))
       (and c (component-inputs c) c)))
   (let* ((names (entries root))
          (declared (map (compose symbol->string component-name) selected)))
     (append (lset-intersection string=? declared names)
             (lset-difference string=? names declared)))))

(define (file-kind path)
  ;; lstat on every segment prevents even a nested tree from escaping.
  (catch 'system-error
    (lambda ()
      (let ((type (stat:type (lstat path))))
        (when (eq? type 'symlink) (error "symlink in dotfiles input" path))
        type))
    (lambda args
      (if (= (system-error-errno args) ENOENT) #f (apply throw args)))))

(define (excluded? name)
  (or (string-prefix? "." name) (string-prefix? "#" name)
      (string-suffix? "~" name)
      (string-match "(^|[-_.])(backup|secrets?|credentials?|passwords?|tokens?|private|authinfo|cache|history|bookmarks|state|bak|key|pem|gpg|swp)([-_.]|$)"
                    (string-downcase name))))

(define (checked root base path)
  (fold (lambda (part dir)
          (let ((child (if dir (join dir part) part)))
            (file-kind (join root child))
            child))
        base (string-split (safe-path path) #\/)))

(define (explicit-files root files)
  "Accept XDG destinations with relative site sources or Guix file-like values."
  (map (match-lambda
         ((target source)
          (safe-path target)
          (cond ((string? source)
                 (unless (and root (eq? 'regular (file-kind (join root (checked root #f source)))))
                   (error "missing input under #:dots" source)))
                ((not (file-like? source)) (error "expected a Guix file" source)))
          (list target source))
         (bad (error "expected (destination source)" bad))) files))

(define (component-directory c)
  (let ((name (symbol->string (component-name c))))
    (unless (string-match "^[a-zA-Z0-9][a-zA-Z0-9._+-]*$" name)
      (error "invalid component directory" name))
    name))

(define* (config-inputs c #:key (files '()) (trees '()) (layouts '()))
  "Select FILES and (directory suffix ...) TREES below this component's name."
  (define base (component-directory c))
  (lambda (root)
    (define (kind path) (file-kind (join root path)))
    (define (entry from rel)
      (list (join base rel) (join from rel)))
    (define (walk from rel suffixes)
      (let ((path (join from rel)))
        (case (kind path)
          ((directory)
           (append-map (lambda (name)
                         (if (excluded? name) '()
                             (walk from (join rel name) suffixes)))
                       (entries (join root path))))
          ((regular)
           (if (any (lambda (s) (string-suffix? s rel)) suffixes)
               (list (entry from rel)) '()))
          (else '()))))
    (unless (eq? (kind base) 'directory)
      (error "missing program directory" (join root base)))
    (append-map
     (lambda (from)
       (append
        (filter-map (lambda (rel)
                      (and (not (excluded? (basename rel)))
                           (eq? (kind (checked root from rel)) 'regular)
                           (entry from rel)))
                    files)
        (append-map (match-lambda
                      ((dir . suffixes)
                       (checked root from dir)
                       (walk from dir suffixes)))
                    trees)))
     (cons base (map (lambda (layout) (checked root base layout)) layouts)))))

(define (component-files root c)
  (let ((rule (component-inputs c)))
    (unless rule (error "component has no conventional inputs" (component-name c)))
    (rule root)))

(define (validate-targets rows)
  "Reject duplicate targets and file/directory overlaps, naming both owners."
  (let ((targets (make-hash-table)))
    (for-each
     (lambda (row)
       (let ((path (safe-path (car row))))
         (let loop ((path path))
           (when (hash-ref targets path)
             (error "conflicting file producers" (hash-ref targets path) row))
           (unless (equal? "." (dirname path)) (loop (dirname path))))
         (hash-set! targets path row)))
     (sort (list-copy rows) (lambda (a b) (string<? (car a) (car b))))))
  rows)

(define (imported-config-files root plans)
  (map (match-lambda
         ((target path)
          (list target (if (string? path) (local-file (join root path) "dots-input") path))))
       (validate-targets
        (append-map third plans))))

(define (report-imports root plans)
  (define (report msg . args) (apply format (current-error-port) msg args))
  ;; These are the same validated file plans used to construct Home.
  (define rows (append-map third plans))
  (for-each (lambda (row) (report "  ~a -> ~~/.config/~a~%" (cadr row) (car row))) rows)
  (define (visit path)
    (let ((prefix (string-append path "/")))
      (cond ((member path (map cadr rows)) #t)
            ((any (lambda (row) (string-prefix? prefix (cadr row))) rows)
             (for-each (lambda (child) (visit (join path child)))
                       (entries (join root path))))
            (else (report "Unclaimed ~a (add #:config-files or leave out)~%" path)))))
  (for-each visit (entries root))
  (report "Review inputs before building. Guix store files are publicly readable.~%"))

(define-generic user-file-plans)
(define-method (user-file-plans u m) '())

(define (generated-outputs c d)
  (define (rows prefix files method)
    (map (lambda (file) (list (string-append prefix (car file))
                              (component-name c) method)) files))
  (append (rows ".config/" (resolve component-config-files c d) 'component-config-files)
          (rows "" (resolve component-home-files c d) 'component-home-files)))

(define (validate-plans d plans)
  (validate-targets
   (append (map (lambda (row) (cons (string-append ".config/" (car row)) (cdr row)))
                (append-map third plans))
           (if d (append-map (lambda (c) (generated-outputs c d)) (desktop-all d)) '())))
  plans)
