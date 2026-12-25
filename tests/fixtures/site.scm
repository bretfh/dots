(use-modules (dots) (dots desktop theme ef-dream) (dots desktop editor emacs)
             (dots desktop editor vim) (oop goops)
             (gnu home services) (gnu services) (guix gexp))

(define-component clock-bar <bar>
  (packages (c) '())
  (config-files (c d)
    (list (list "clock/format" (plain-file "clock-format" "%H:%M")))))
(define-class <laptop> (<machine>))
(define-method (user-services (u <user>) (m <laptop>))
  (cons (simple-service 'laptop-only home-files-service-type
                        (list (list ".laptop" (plain-file "laptop" "yes"))))
        (next-method)))
(define-desktop desk
  (theme ef-dream)
  (editor emacs vim)
  (bar clock-bar))
(define ada (user #:name "ada" #:dots "dots" #:desktop desk))
(site #:machines (list (machine #:class <laptop> #:host "laptop" #:users (list ada))
                       (machine #:host "tower" #:users (list ada))))
