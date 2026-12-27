(use-modules (dots))

(define-desktop desk
  (inherit default-desktop)
  (session niri sway))

(define owner (user #:name "ada" #:desktop desk #:dots "dots"))

(site (machine #:host "laptop" #:users (list owner)))
