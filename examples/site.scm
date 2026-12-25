(use-modules (dots))

(define-desktop desk
  (inherit default-desktop)
  (session niri sway))

(define owner (user #:name "ada" #:desktop desk #:dots "dots"))

(site #:machines (list (machine #:host "laptop" #:users (list owner))))
