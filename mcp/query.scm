(use-modules (json) (ice-9 match) (dots introspect))

(define (answer machines tool args)
  (let ((arg (lambda (k) (let ((v (assoc-ref args k))) (if (eq? v 'null) #f v)))))
    (match tool
      ("machines" (machines-report machines))
      ("desktop" (desktop-report machines (arg "machine") (arg "user")))
      ("component" (component-report machines (arg "machine") (arg "user")
                                     (arg "name") (arg "build")))
      ("question" (generic-report (arg "name"))))))

(match (command-line)
  ((_ root person tool args out)
   (add-to-load-path root)
   (let ((result
          (catch #t
            (lambda ()
              (answer (module-ref (resolve-interface (call-with-input-string person read))
                                  'machines)
                      tool
                      (json-string->scm args)))
            (lambda (key . rest)
              `((error . ,(match (cons key rest)
                            (('misc-error _ message (args ...) . _)
                             (apply format #f message args))
                            (_ (format #f "~a ~s" key rest)))))))))
     (call-with-output-file out
       (lambda (port) (scm->json result port #:pretty #t))))))
