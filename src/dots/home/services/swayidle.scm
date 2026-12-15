;;; swayidle -- locks the session on idle and before sleep. It does not know
;;; what a lock screen is; it asks the desktop what fills the lock role.

(define-module (dots home services swayidle)
  #:use-module (oop goops)
  #:use-module (ice-9 format)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:export (<swayidle> swayidle))

(define-component swayidle <idle>
  #:slots ((timeout #:init-keyword #:timeout #:init-value 600 #:getter swayidle-timeout))
  (launch (c) "swayidle -w")
  (trait (c trait desktop)
    (let ((start (component-autostart c desktop))
          (flag "\"${XDG_RUNTIME_DIR:-/tmp}/dots-swayidle-held\""))
      (and (eq? trait 'awake) start
           (list (string-append "pkill -x swayidle && touch " flag)
                 (string-append "[ -e " flag " ] && rm " flag " && setsid -f " start)))))
  (autostart (c desktop)
    (let ((lock (and=> (desktop-lock desktop) component-command)))
      (and lock
           (format #f "~a timeout ~a '~a -d' before-sleep '~a -d'"
                   (component-launch c) (swayidle-timeout c) lock lock)))))
