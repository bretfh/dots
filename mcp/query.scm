(use-modules (json) (ice-9 match) (dots site machine) (dots site) (dots tools methods) (dots tools inspect) (dots tools commands))

(define (answer machines tool args)
  (let ((arg (lambda (k) (let ((v (assoc-ref args k))) (if (eq? v 'null) #f v)))))
    (match tool
      ("machines" (machines-report machines))
      ("desktop" (desktop-report machines (arg "machine") (arg "user")))
      ((or "explain" "commands" "intents" "plan-command")
       (let* ((m (pick-machine machines (arg "machine")))
              (u (and (or (arg "user") (pair? (machine-users m))) (pick-user m (arg "user"))))
              (index (if u (explanation-index u m) (machine-index m))))
         (match tool
           ("plan-command"
            (match (command-plan index (arg "name") (arg "value") (arg "session"))
              ((? string? reason) (error reason))
              ((entry . value) `((entry . ,entry) (argument . ,value)))))
           ("commands" (command-report index))
           ("intents" (intent-report index))
           (_ (explain-report index (arg "name"))))))
      ("component" (component-report machines (arg "machine") (arg "user")
                                     (arg "name") (arg "build")))
      ("question" (generic-report (arg "name"))))))

(match (command-line)
  ((_ root tool args out)
   (define entry (string-append root "/site.scm"))
   (let ((result
          (catch #t
            (lambda ()
              (answer (site-machines (load-site entry)) tool (json-string->scm args)))
            (lambda (key . rest)
              `((error . ,(match (cons key rest)
                            (('misc-error _ message (args ...) . _)
                             (apply format #f message args))
                            (_ (format #f "~a ~s" key rest)))))))))
     (call-with-output-file out
       (lambda (port) (scm->json result port #:pretty #t))))))
