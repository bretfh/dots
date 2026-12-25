(define-module (dots component agent models)
  #:use-module (guix records)
  #:use-module (dots component)
  #:use-module (dots component intent)
  #:use-module (oop goops)
  #:use-module (dots build resolution)
  #:use-module (guix gexp)
  #:use-module (gnu packages)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu home services shepherd)
  #:use-module (dots component agent base)
  #:use-module (srfi srfi-1)
  #:export (model model? model-name model-file model-port model-context
            model-gpu-layers model-description model-base-url
            validate-models model-components))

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

(define (validate-models models)
  (validate-resources 'model models model-name)
  (let ((ports (map model-port models)))
    (unless (and (every (lambda (p) (and (exact-integer? p) (<= 1 p 65535))) ports)
                 (= (length ports) (length (delete-duplicates ports))))
      (error "model ports must be distinct and in 1..65535" ports))))

(define-component local-models <application>
  #:slots ((models #:init-keyword #:models #:init-value '() #:getter instances))
  (description (c) "Local models started on demand by Shepherd.")
  (launch (c) #f)
  (packages (c) '("llama-cpp"))
  (intents (c context)
    (map (lambda (action)
           (intent #:name (string->symbol (string-append action "-model"))
                   #:description (string-append (string-capitalize action) " a local model via Shepherd.")
                   #:command (string-append "herd " action) #:scope 'home
                   #:argument 'model #:prefix "model-" #:choices (map model-name (instances c))))
         '("start" "stop")))
  (services (c context)
    (list (simple-service 'dots-models home-shepherd-service-type
                          (map model-shepherd-service (instances c))))))

(define (runtime models) (list (make <local-models> #:models models)))

(define (model-components models)
  (if (null? models) '() (resolve runtime models)))
