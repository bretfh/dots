(define-module (dots component agent models)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (gnu packages)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu home services shepherd)
  #:use-module (dots desktop)
  #:export (model model? model-name model-file model-port model-context
            model-gpu-layers model-description model-base-url
            model-services))

(define-record-type* <model> model make-model
  model?
  (name        model-name)
  (file        model-file)
  (port        model-port        (default 11434))
  (context     model-context     (default 0))
  (gpu-layers  model-gpu-layers  (default #f))
  (description model-description (default "")))

(define (model-base-url m)
  (string-append "http://127.0.0.1:" (number->string (model-port m)) "/v1"))

(define (model-shepherd-service m)
  (shepherd-service
   (provision (list (string->symbol (string-append "model-" (model-name m)))))
   (documentation (string-append "llama-server for " (model-name m)))
   (auto-start? #f)
   (start #~(make-forkexec-constructor
             (list #$(file-append (specification->package "llama-cpp") "/bin/llama-server")
                   "-m" #$(model-file m)
                   "--host" "127.0.0.1"
                   "--port" #$(number->string (model-port m))
                   "-c" #$(number->string (model-context m))
                   #$@(if (model-gpu-layers m)
                          (list "-ngl" (number->string (model-gpu-layers m)))
                          '()))
             #:log-file (string-append (or (getenv "XDG_STATE_HOME")
                                           (string-append (getenv "HOME") "/.local/state"))
                                       "/model-" #$(model-name m) ".log")))
   (stop #~(make-kill-destructor))))

(define (model-services d)
  (if (null? (desktop-models d))
      '()
      (list (simple-service 'dots-models home-shepherd-service-type
                            (map model-shepherd-service (desktop-models d))))))
