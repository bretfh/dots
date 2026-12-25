(use-modules (dots))

(define-desktop desk
  (inherit default-desktop)
  (session niri sway)
  (editor emacs))

(define guest (user #:name "guest" #:desktop desk))
(define demo (machine #:host "demo" #:users (list guest)))

(site #:machines (list demo))
