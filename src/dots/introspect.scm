(define-module (dots introspect)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (ice-9 textual-ports)
  #:use-module (ice-9 format)
  #:use-module (guix gexp)
  #:use-module (guix store)
  #:use-module (guix monads)
  #:use-module (guix derivations)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:use-module (dots machine)
  #:use-module (dots user)
  #:use-module (dots site)
  #:use-module (dots theme base)
  #:use-module (dots agent base)
  #:export (machines-report desktop-report component-report generic-report
            question-generics reference-markdown))

(define (name-of class) (symbol->string (class-name class)))

(define (lineage x)
  (list->vector
   (map name-of
        (take-while (lambda (c) (not (memq c (list <object> <top>))))
                    (class-precedence-list (class-of x))))))

(define (pick-machine machines host)
  (if host
      (or (machine-named machines host) (error "no machine" host))
      (current-machine machines)))

(define (pick-user m name)
  (let ((want (or name (getenv "DOTS_USER") (getenv "USER"))))
    (or (find (lambda (u) (string=? (user-name u) want)) (machine-users m))
        (error "no user" want "on" (machine-host-name m)))))

(define (pick-desktop machines host user)
  (let* ((m (pick-machine machines host))
         (u (pick-user m user)))
    (or (user-desktop u m)
        (error "no desktop for" (user-name u) "on" (machine-host-name m)))))

(define (component-label c) (symbol->string (component-name c)))

(define (machines-report machines)
  (list->vector
   (map (lambda (m)
          `((host . ,(machine-host-name m))
            (classes . ,(lineage m))
            (address . ,(or (machine-address m) 'null))
            (current . ,(string=? (machine-host-name m) (current-hostname)))
            (users . ,(list->vector
                       (map (lambda (u)
                              `((name . ,(user-name u))
                                (desktop . ,(and (user-desktop u m) #t))))
                            (machine-users m))))))
        machines)))

(define (desktop-report machines host user)
  (let ((d (pick-desktop machines host user)))
    `((roles . ,(map (match-lambda
                       ((role . components)
                        (cons role
                              (list->vector
                               (map (lambda (c)
                                      `((name . ,(component-label c))
                                        (class . ,(name-of (class-of c)))))
                                    components)))))
                     (desktop-named-roles d)))
      (theme . ,(symbol->string (theme-name (desktop-theme d))))
      (mcp-servers . ,(list->vector (map mcp-server-name (desktop-mcp-servers d))))
      (skills . ,(list->vector (map skill-name (desktop-skills d))))
      (packages . ,(list->vector
                    (map (lambda (p) (if (string? p) p (object->string p)))
                         (desktop-packages d)))))))

(define (question-generics)
  (let ((core (resolve-interface '(dots core))))
    (filter-map (lambda (sym)
                  (let ((v (module-ref core sym)))
                    (and (is-a? v <generic>)
                         (not (every (lambda (m) (is-a? m <accessor-method>))
                                     (generic-function-methods v)))
                         (cons sym v))))
                (sort (module-map (lambda (sym _) sym) core)
                      (lambda (a b) (string<? (symbol->string a) (symbol->string b)))))))

(define (method-doc m)
  (or (procedure-documentation (method-procedure m)) 'null))

(define (specializer-names m)
  (let loop ((s (method-specializers m)) (acc '()))
    (cond ((null? s) (list->vector (reverse acc)))
          ((pair? s) (loop (cdr s) (cons (name-of (car s)) acc)))
          (else (list->vector (reverse (cons "rest" acc)))))))

(define (answers-for c)
  (let ((chain (take-while (lambda (k) (not (eq? k <component>)))
                           (class-precedence-list (class-of c)))))
    (filter-map
     (match-lambda
       ((sym . g)
        (let ((own (filter (lambda (m)
                             (let ((s (method-specializers m)))
                               (and (pair? s) (memq (car s) chain))))
                           (generic-function-methods g))))
          (and (pair? own)
               `((question . ,(symbol->string sym))
                 (on . ,(list->vector
                         (map (lambda (m) (name-of (car (method-specializers m))))
                              own))))))))
     (question-generics))))

(define (built-text store obj)
  (let ((path (run-with-store store
                (mlet %store-monad ((drv (lower-object obj)))
                  (mbegin %store-monad
                    (built-derivations (list drv))
                    (return (derivation->output-path drv)))))))
    (file-text path)))

(define (file-text path)
  (let ((st (stat path)))
    (cond ((eq? (stat:type st) 'directory) `((directory . ,path)))
          ((> (stat:size st) 65536) `((path . ,path) (size . ,(stat:size st))))
          (else `((path . ,path) (text . ,(call-with-input-file path get-string-all)))))))

(define (file-report store build? entry)
  (match entry
    ((target obj . _)
     (cons target
           (cond ((plain-file? obj)
                  (let ((c (plain-file-content obj)))
                    `((text . ,(if (string? c) c "<binary>")))))
                 ((local-file? obj) (file-text (local-file-absolute-file-name obj)))
                 ((string? obj) `((text . ,obj)))
                 (build? (built-text store obj))
                 (else `((unbuilt . ,(object->string obj)))))))))

(define (component-report machines host user name build?)
  (let* ((d (pick-desktop machines host user))
         (c (or (find (lambda (c) (or (string=? (component-label c) name)
                                      (string=? (name-of (class-of c)) name)))
                      (desktop-all d))
                (error "no component" name))))
    (with-store store
      (let ((files (lambda (entries)
                     (map (lambda (e) (file-report store build? e)) entries))))
        `((name . ,(component-label c))
          (classes . ,(lineage c))
          (primary . ,(and (memq c (desktop-primaries d)) #t))
          (launch . ,(or (component-launch c) 'null))
          (answers . ,(list->vector (answers-for c)))
          (config-files . ,(files (component-config-files c d)))
          (home-files . ,(files (component-home-files c d)))
          (etc-files . ,(files (component-etc-files c d))))))))

(define (generic-report name)
  (if name (one-generic name) (all-generics)))

(define (all-generics)
  (list->vector
   (map (match-lambda
          ((sym . g)
           `((question . ,(symbol->string sym))
             (doc . ,(let ((base (find (lambda (m)
                                          (let ((s (method-specializers m)))
                                            (and (pair? s) (eq? (car s) <component>))))
                                        (generic-function-methods g))))
                       (if base (method-doc base) 'null))))))
        (question-generics))))

(define (one-generic name)
  (let ((g (or (assq-ref (question-generics) (string->symbol name))
               (error "no question" name))))
    `((question . ,name)
      (methods . ,(list->vector
                   (map (lambda (m)
                          `((on . ,(specializer-names m))
                            (doc . ,(method-doc m))))
                        (generic-function-methods g)))))))

(define (chain-text x)
  (string-join (vector->list (lineage x)) " < "))

(define (desktops-of machines)
  (append-map (lambda (m)
                (filter-map (lambda (u)
                              (let ((d (user-desktop u m)))
                                (and d (list m u d))))
                            (machine-users m)))
              machines))

(define (names components)
  (string-join (map (lambda (c) (string-append "`" (component-label c) "`")) components)
               ", "))

(define (default-doc g)
  (let ((base (find (lambda (m)
                      (let ((s (method-specializers m)))
                        (and (pair? s) (eq? (car s) <component>))))
                    (generic-function-methods g))))
    (and base (procedure-documentation (method-procedure base)))))

(define (one-line text)
  (string-join (string-tokenize text (char-set-complement (char-set #\newline))) " "))

(define (answerers g)
  (filter-map (lambda (m)
                (let ((s (method-specializers m)))
                  (and (pair? s) (not (eq? (car s) <component>))
                       (string-append "`" (name-of (car s)) "`"))))
              (generic-function-methods g)))

(define (reference-markdown machines)
  (let* ((desktops (desktops-of machines))
         (components (delete-duplicates
                      (append-map (match-lambda ((m u d) (desktop-all d))) desktops)
                      (lambda (a b) (eq? (class-of a) (class-of b))))))
    (with-output-to-string
      (lambda ()
        (format #t "# dots reference~%~%")
        (format #t "Rendered from the GOOPS objects at home build time. The dots MCP server answers the same questions against the checkout as it is now.~%~%")
        (format #t "## Machines~%~%")
        (for-each (lambda (m)
                    (format #t "- **~a**: ~a; users: ~a~@[; deployed to ~a~]~%"
                            (machine-host-name m) (chain-text m)
                            (string-join (map user-name (machine-users m)) ", ")
                            (machine-address m)))
                  machines)
        (format #t "~%## Desktops~%")
        (for-each
         (match-lambda
           ((m u d)
            (format #t "~%### ~a on ~a~%~%" (user-name u) (machine-host-name m))
            (format #t "| role | primary | fallbacks |~%|---|---|---|~%")
            (for-each (match-lambda
                        ((role . (primary . rest))
                         (format #t "| ~a | `~a` | ~a |~%" role (component-label primary) (names rest)))
                        (_ #f))
                      (desktop-named-roles d))
            (format #t "~%theme `~a`; MCP servers: ~a; skills: ~a~%"
                    (theme-name (desktop-theme d))
                    (string-join (map mcp-server-name (desktop-mcp-servers d)) ", ")
                    (string-join (map skill-name (desktop-skills d)) ", "))))
         desktops)
        (format #t "~%## Questions~%~%")
        (format #t "Generics in `(dots core)`. A component answers one with `define-method` on its class, same arity as the default.~%~%")
        (for-each (match-lambda
                    ((sym . g)
                     (let ((doc (default-doc g))
                           (by (answerers g)))
                       (format #t "- `~a`: ~a~%" sym
                               (string-join
                                (append (if doc (list (one-line doc)) '())
                                        (if (null? by) '()
                                            (list (string-append "Answered by " (string-join by ", ") "."))))
                                " ")))))
                  (question-generics))
        (format #t "~%## Components~%~%")
        (for-each (lambda (c)
                    (format #t "- `~a` (~a): ~a~%"
                            (component-label c) (chain-text c)
                            (string-join (map (lambda (a) (assq-ref a 'question)) (answers-for c)) ", ")))
                  components)))))
