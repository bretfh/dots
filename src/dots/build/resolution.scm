;;; Capture answers for one evaluation. Keys are the generic and the actual
;;; objects it was asked about, never a hostname or a printed package name.
(define-module (dots build resolution)
  #:use-module (srfi srfi-1)
  #:use-module (oop goops)
  #:export (declaration-file site-root check-keywords make-site-object with-resolution resolve resolution-answers))

(define current-answers (make-parameter #f))

(define-syntax-rule (with-resolution body ...)
  (parameterize ((current-answers (or (current-answers) (make-hash-table))))
    body ...))

(define (resolution-answers question)
  "Argument lists paired with the values already used for QUESTION."
  (if (current-answers) (hashq-ref (current-answers) question '()) '()))

(define (resolve question . arguments)
  "Answer QUESTION once per set of objects in the current request."
  (let* ((table (current-answers))
         (entry (and table
                     (find (lambda (row)
                             (and (= (length arguments) (length (car row)))
                                  (every eq? arguments (car row))))
                           (resolution-answers question)))))
    (if entry (cdr entry)
        (let ((value (apply question arguments)))
          (when table
            (hashq-set! table question
                        (acons arguments value (resolution-answers question))))
          value))))

(define site-root (make-parameter #f))

;; Guile accepts repeated keywords by default. Treat them as mistakes.
(define (check-keywords args)
  (let loop ((rest args) (seen '()))
    (unless (null? rest)
      (unless (and (keyword? (car rest)) (pair? (cdr rest)))
        (error "expected keyword and value" rest))
      (when (memq (car rest) seen) (error "repeated keyword" (car rest)))
      (loop (cddr rest) (cons (car rest) seen)))))

(define (declaration-file source)
  "Normalize load-path-relative source locations while the site is on %load-path."
  (or (and source (not (absolute-file-name? source))
           (and=> (search-path %load-path source) canonicalize-path))
      source))


(define (make-site-object class . args)
  "Construct CLASS with the site's own slots. GOOPS normally ignores
unknown init keywords, which would silently discard a misspelled setting."
  (check-keywords args)
  (let ((keys (map slot-definition-init-keyword (class-slots class))))
    (let loop ((rest args))
      (unless (null? rest)
        (unless (memq (car rest) keys)
          (error "unknown keyword" (class-name class) (car rest)))
        (loop (cddr rest)))))
  (apply make class args))
