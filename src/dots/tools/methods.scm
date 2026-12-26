(define-module (dots tools methods)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (ice-9 textual-ports)
  #:use-module (ice-9 format)
  #:use-module (guix gexp)
  #:use-module (guix store)
  #:use-module (guix monads)
  #:use-module (guix derivations)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module (dots desktop profile base)
  #:use-module (dots site machine)
  #:use-module (dots site user)
  #:use-module (dots site)
  #:use-module (dots desktop theme base)
  #:use-module (dots component agent base)
  #:use-module (dots component agent models)
  #:export (method-chain profile-report machines-report desktop-report component-report generic-report
            agent-fields question-generics reference-markdown lineage pick-machine pick-user))

(define (name-of class) (symbol->string (class-name class)))

(define (lineage x)
  (list->vector
   (map name-of
        (take-while (lambda (c) (not (memq c (list <object> <top>))))
                    (class-precedence-list (class-of x))))))

(define (pick-machine machines host)
  (select-machine machines #:host (or host (getenv "DOTS_HOSTNAME"))))

(define (pick-user m name)
  (select-user (list m) #:host (machine-host-name m)
               #:user (or name (getenv "DOTS_USER"))))

(define (pick-desktop machines host user)
  (let* ((m (pick-machine machines host))
         (u (pick-user m user)))
    (or (user-components u m)
        (error "no configured components for" (user-name u) "on" (machine-host-name m)))))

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

(define (profile-report p d)
  (let ((plan (profile-resolution p d)))
    `((name . ,(car plan))
      (traits . ,(list->vector (map (lambda (t) (format #f "~a" t)) (profile-traits p))))
      (optional-traits . ,(list->vector (map (lambda (t) (format #f "~a" t)) (optional-traits p))))
      (unsupported . ,(and (not (list? plan)) (format #f "~a" (cdr plan))))
      (effects . ,(if (list? plan) (list->vector (map car (cdr plan))) #())))))

(define (agent-fields c d)
  "Only resource names, shared by MCP and the installed inspection snapshot."
  `((servers . ,(list->vector (map mcp-server-name (agent-servers c d))))
    (skills . ,(list->vector (map skill-name (agent-skills c d))))
    (models . ,(list->vector (map model-name (agent-models c d))))))

(define (desktop-report machines host user)
  (define (memq-primary? c d) (and (memq c (desktop-primaries d)) #t))
  (let ((d (pick-desktop machines host user)))
    `((roles . ,(map (match-lambda
                       ((role . components)
                        (cons role
                              (list->vector
                               (map (lambda (c)
                                      `((name . ,(component-label c))
                                        (class . ,(name-of (class-of c)))
                                        (primary . ,(memq-primary? c d))
                                        ,@(if (is-a? c <agent>) (agent-fields c d) '())))
                                    components)))))
                     (desktop-named-roles d)))
      (sessions . ,(list->vector
                    (map (lambda (s)
                           `((name . ,(component-label s))
                             (providers . ,(map (match-lambda
                                                  ((role . c) (cons role (and c (component-label c)))))
                                                (desktop-providers d #:session s)))
                             (profiles . ,(list->vector
                                           (map (lambda (p) (profile-report p (desktop-for-session d s)))
                                                (desktop-profiles d))))
                             (provides . ,(list->vector (map symbol->string
                                                             (component-provides s))))))
                         (desktop-compositors d))))
      (theme . ,(and=> (desktop-theme d) (compose symbol->string theme-name)))
      (applications . ,(list->vector (map component-label (desktop-applications d))))
      (profiles . ,(list->vector (map (lambda (p) (profile-report p d)) (desktop-profiles d))))
      (models . ,(list->vector (map model-name (desktop-models d))))
      (mcp-servers . ,(list->vector (map mcp-server-name (desktop-mcp-servers d))))
      (skills . ,(list->vector (map skill-name (desktop-skills d))))
      (packages . ,(list->vector
                    (map (lambda (p) (if (string? p) p (object->string p)))
                         (desktop-packages d)))))))

(define (module-generics name)
  (let ((core (resolve-interface name)))
    (filter-map (lambda (sym)
                  (let ((v (module-ref core sym)))
                    (and (not (eq? sym 'component-intents))
                         (is-a? v <generic>)
                         (not (every (lambda (m) (is-a? m <accessor-method>))
                                     (generic-function-methods v)))
                         (cons sym v))))
                (sort (module-map (lambda (sym _) sym) core)
                      (lambda (a b) (string<? (symbol->string a) (symbol->string b)))))))

(define (component-generics) (module-generics '(dots component)))

;; Keep pair dispatch separate from single-component clauses.
(define (question-generics)
  (append (component-generics)
          (module-generics '(dots site machine))
          (module-generics '(dots site user))
          (list (cons 'session-start session-start)
                (cons 'open-editor open-editor))))

(define (default-method g)
  (find (lambda (m)
          (let ((s (method-specializers m)))
            (cond ((eq? g session-start) (equal? s (list <session> <component> <top>)))
                  ((eq? g open-editor) (equal? s (list <editor> <top>)))
                  (else (and (pair? s) (memq (car s) (list <component> <machine> <user>)))))))
        (generic-function-methods g)))

(define (method-doc m)
  (or (and m (and=> (method-procedure m) procedure-documentation)) 'null))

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
     (component-generics))))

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

(define (method-chain generic . arguments)
  "Return applicable methods in dispatch order, without calling GENERIC."
  (map specializer-names (or (compute-applicable-methods generic arguments) '())))

(define (decision g . args)
  "Report the most specific applicable method and its result."
  `((on . ,(car (apply method-chain g args)))
    (methods . ,(list->vector (apply method-chain g args)))
    (command . ,(or (apply g args) 'null))))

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
          (description . ,(component-description c))
          (implementation . ,(symbol->string (component-implementation c)))
          (classes . ,(lineage c))
          (primary . ,(and (memq c (desktop-primaries d)) #t))
          ,@(if (is-a? c <agent>) (agent-fields c d) '())
          (provides . ,(list->vector (map symbol->string (component-provides c))))
          (launch . ,(or (component-launch c) 'null))
          (answers . ,(list->vector (answers-for c)))
          ,@(if (is-a? c <editor>)
                `((open-editor . ,(decision open-editor c (desktop-terminal d))))
                '())
          (session-start . ,(list->vector
                             (map (lambda (s)
                                    `((session . ,(component-label s))
                                      ,@(decision session-start s c (desktop-for-session d s))))
                                  (desktop-compositors d))))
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
             (doc . ,(method-doc (default-method g))))))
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
                              (let ((d (user-components u m)))
                                (and d (list m u d))))
                            (machine-users m)))
              machines))

(define (names components)
  (string-join (map (lambda (c) (string-append "`" (component-label c) "`")) components)
               ", "))

(define (default-doc g)
  (let ((doc (method-doc (default-method g))))
    (and (string? doc) doc)))

(define (one-line text)
  (string-join (string-tokenize text (char-set-complement (char-set #\newline))) " "))

(define (answerers g)
  (let ((base (default-method g)))
    (filter-map
     (lambda (m)
       (and (not (eq? m base))
            (let ((names (vector->list (specializer-names m))))
              (string-append "`" (string-join (delete "<top>" names) " ") "`"))))
     (generic-function-methods g))))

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
        (format #t "~%## User environments~%")
        (for-each
         (match-lambda
           ((m u d)
            (format #t "~%### ~a on ~a~%~%" (user-name u) (machine-host-name m))
            (for-each
             (lambda (s)
               (let ((view (if s (desktop-for-session d s) d)))
                 (when s (format #t "#### ~a~%~%" (component-label s)))
                 (format #t "| role | primary | alternatives |~%|---|---|---|~%")
                 (for-each
                  (lambda (provider entries)
                    (let ((c (cdr provider)))
                      (when (or c (pair? entries))
                        (format #t "| ~a | ~a | ~a |~%" (car provider)
                                (if c (component-label c) "none")
                                (names (delq c entries))))))
                  (desktop-providers view) (desktop-roles view))
                 (for-each
                  (lambda (p)
                    (let ((plan (profile-resolution p view)))
                      (format #t "~%Profile `~a` — ~a.~%" (car plan)
                              (if (list? plan) (string-join (map car (cdr plan)) ", ")
                                  (format #f "unsupported trait ~a" (cdr plan))))))
                  (desktop-profiles d))))
             (if (null? (desktop-compositors d)) '(#f) (desktop-compositors d)))
            (when (desktop-theme d)
              (format #t "~%Theme `~a`~%" (theme-name (desktop-theme d))))
            (for-each
             (lambda (a)
               (format #t "~%Agent `~a`~%~%MCP servers: ~a~%~%Skills: ~a~%~%Models: ~a~%"
                       (component-name a)
                       (string-join (map mcp-server-name (agent-servers a d)) ", ")
                       (string-join (map skill-name (agent-skills a d)) ", ")
                       (string-join (map model-name (agent-models a d)) ", ")))
             (desktop-agents d))))
         desktops)
        (format #t "~%## Questions~%~%")
        (format #t "Component questions live in `(dots component)`. `session-start` and `open-editor` in `(dots desktop)` dispatch on both participants.~%~%")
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
