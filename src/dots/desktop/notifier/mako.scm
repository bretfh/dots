;;; mako (notification daemon) config generated from a <theme>. mako uses an INI
;;; file: a headerless global block plus [criteria] sections. The surface is
;;; transparent, so the niri "notifications" layer-rule blur is the chrome.
;;; Returns home-xdg-configuration-files entries.

(define-module (dots desktop notifier mako)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots desktop theme base)
  #:use-module (dots config ini)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module ((dots desktop mode base) #:select (mode-effect))
  #:export (mako-config
            <mako> mako))

(define (mako-config theme)
  "Return the mako config contents themed from THEME."
  (define font (theme-fonts theme))
  (ini
   `((#f (font . ,(string-append (fonts-mono font) " 11"))
         (background-color . "#00000000")
         (text-color . ,(theme-color theme 'fg))
         (border-size . 0)
         (border-radius . 0)
         (padding . 8)
         (default-timeout . 6000)
         (anchor . top-right))
     ("urgency=high" (default-timeout . 0))
     ("mode=do-not-disturb" (invisible . 1)))))

(define-component mako <notifier>
  (description (c) "Mako handles notifications. The quiet trait controls its do-not-disturb mode.")
  (packages (c) (cons "libnotify" (next-method)))
  (reload (c) "makoctl reload")
  (trait (c trait desktop)
    (and (eq? trait 'quiet)
         (mode-effect
          (check "modes=$(makoctl mode) || exit 2\nprintf '%s\\n' \"$modes\" | grep -Fxq do-not-disturb")
          (enter "makoctl mode -a do-not-disturb")
          (leave "makoctl mode -r do-not-disturb"))))
  ;; The surface is fully transparent; the compositor's blur on this namespace
  ;; is the whole chrome.
  (layers (c)
    '(("notifications" (radius . 0) (blur? . #t))))
  (config-files (c desktop)
    `(("mako/config"
       ,(plain-file "mako-config" (mako-config (desktop-theme desktop)))))))
