(use-modules (dots))

(define-desktop desk
  (inherit default-desktop)
  (session niri (with-components sway #:editor vim)))

(define guest (user #:name "guest" #:desktop desk))
(define demo (machine #:host "demo" #:users (list guest)))

(site demo)
