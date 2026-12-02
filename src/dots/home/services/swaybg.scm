;;; swaybg, driven by the rice script: it picks a random background and
;;; replaces the running instance, so the same command is both the session
;;; startup and the Mod+W action.

(define-module (dots home services swaybg)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:export (<swaybg> swaybg))

(define-component swaybg <wallpaper>
  (launch (c) "bash ~/.config/rice/wallpaper")
  (config-files (c desktop)
    `(("rice/wallpaper"
       ,(desktop-asset desktop "rice/wallpaper"))
      ("rice/backgrounds"
       ,(desktop-asset desktop "rice/imgs/background" #:recursive? #t)))))
