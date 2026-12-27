(use-modules (dots))

(define-desktop desk
  (inherit default-desktop)
  (session stumpwm)
  (editor vim))

(define guest
  (user #:name "guest" #:desktop desk
        #:packages '("xorg-server" "xdotool" "font-misc-misc" "xprop")
        #:applications (list common-lisp ssh-client network-tools)))
(site (machine #:host "demo" #:users (list guest)))
