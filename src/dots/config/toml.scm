;;; TOML from data. Input is a list of tables; each table is
;;; (NAME (KEY . VALUE) ...). NAME may be a dotted symbol (colors.primary).
;;; Strings are quoted, numbers/booleans typed, symbols emitted bare.

(define-module (dots config toml)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (toml toml-text))

(define (escape s)
  (string-join
   (map (lambda (ch)
          (case ch ((#\\) "\\\\") ((#\") "\\\"") (else (string ch))))
        (string->list s))
   ""))

(define (name->string k) (if (symbol? k) (symbol->string k) k))

(define (value v)
  (cond ((string? v)  (list "\"" (escape v) "\""))
        ((boolean? v) (list (if v "true" "false")))
        ((number? v)  (list (number->string v)))
        ((symbol? v)  (list (symbol->string v)))
        ((vector? v)
         (append (list "[")
                 (append-map (lambda (x i) (append (if (zero? i) '() '(", ")) (value x)))
                             (vector->list v) (iota (vector-length v)))
                 (list "]")))
        (else (list "\"" v "\""))))

(define (table->text t)
  (match t
    ((name . pairs)
     (append (list "[" (name->string name) "]\n")
             (append-map (lambda (kv i)
                           (append (if (zero? i) '() '("\n"))
                                   (list (name->string (car kv)) " = ")
                                   (value (cdr kv))))
                         pairs (iota (length pairs)))))))

(define (toml-text tables)
  (append-map (lambda (t i) (append (if (zero? i) '() '("\n\n")) (table->text t)))
              tables (iota (length tables))))

(define (toml tables)
  "Serialize TABLES -- a list of (NAME (KEY . VALUE) ...) -- to TOML."
  (string-concatenate (toml-text tables)))
