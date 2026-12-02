(define-module (dots config json)
  #:use-module (srfi srfi-1)
  #:export (json-text))

(define (escape s)
  (string-concatenate
   (map (lambda (ch)
          (case ch
            ((#\\) "\\\\")
            ((#\") "\\\"")
            ((#\newline) "\\n")
            ((#\tab) "\\t")
            (else (string ch))))
        (string->list s))))

(define (key->string k) (if (symbol? k) (symbol->string k) k))

(define (joined items render)
  (append-map (lambda (x i) (append (if (zero? i) '() '(", ")) (render x)))
              items (iota (length items))))

(define (object? v)
  (and (list? v) (every (lambda (p) (and (pair? p) (or (string? (car p)) (symbol? (car p))))) v)))

(define (json-text v)
  (cond ((string? v)  (list "\"" (escape v) "\""))
        ((eq? v #t)   (list "true"))
        ((eq? v #f)   (list "false"))
        ((eq? v 'null) (list "null"))
        ((number? v)  (list (number->string v)))
        ((vector? v)  (append '("[") (joined (vector->list v) json-text) '("]")))
        ((object? v)
         (append '("{")
                 (joined v (lambda (p)
                             (append (list "\"" (escape (key->string (car p))) "\": ")
                                     (json-text (cdr p)))))
                 '("}")))
        (else (list "\"" v "\""))))
