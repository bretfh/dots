(use-modules (dots))

(define-desktop panel
  (inherit default-desktop)
  (session niri sway stumpwm)
  (bar eww))

(site (machine #:host "demo"
               #:users (list (user #:name "guest" #:desktop panel
                                   #:packages '("xorg-server" "font-misc-misc")))))
