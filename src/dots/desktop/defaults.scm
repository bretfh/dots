(define-module (dots desktop defaults)
  #:use-module (dots desktop)
  #:use-module (dots package-groups)
  #:use-module (dots desktop theme ef-dream)
  #:use-module (dots desktop session niri)
  #:use-module (dots desktop bar waybar)
  #:use-module (dots desktop picker fuzzel)
  #:use-module (dots desktop terminal alacritty)
  #:use-module (dots desktop editor emacs)
  #:use-module (dots desktop notifier mako)
  #:use-module (dots desktop lock gtklock)
  #:use-module (dots desktop idler swayidle)
  #:use-module (dots desktop toolkit gtk)
  #:export (default-desktop session-desktop))

;; Only a graphical Home opts into these choices. Headless agents and
;; applications contribute their own packages, files and services.
(define-desktop default-desktop
  (package-groups (list daily-tools desktop-tools desktop-fonts))
  (theme ef-dream)
  (session niri)
  (bar waybar)
  (picker fuzzel)
  (terminal alacritty)
  (editor emacs)
  (notifier mako)
  (lock gtklock)
  (idler swayidle)
  (toolkit gtk))

(define (session-desktop session)
  "Use the shared defaults with just SESSION."
  (desktop (inherit default-desktop) (session session)))
