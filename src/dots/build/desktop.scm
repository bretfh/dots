;;; Turn a desktop and its session services into Guix Home inputs.
(define-module (dots build desktop)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module (gnu home services desktop)
  #:use-module (gnu home services sound)
  #:use-module (dots desktop)
  #:use-module (dots desktop login)
  #:use-module (dots desktop theme switch)
  #:use-module (dots component agent usage)
  #:use-module (dots desktop profile base)
  #:export (desktop-home-services))

(define* (desktop-home-services d home #:key (extra-config '()))
  "Render D for HOME, including optional additional XDG configuration files."
  (append
   (if (desktop-session d)
       (list (service home-dbus-service-type) (service home-pipewire-service-type))
       '())
   (list (service home-xdg-configuration-files-service-type
                  (append (if (desktop? d)
                              (append (session-files d) (switchable-config-files d home))
                              (desktop-config-files d))
                          extra-config))
         (simple-service 'desktop-home-files home-files-service-type
                         (desktop-home-files d)))
   (desktop-services d)
   (if (desktop? d) (theme-switch-services d home) '())
   (agent-tool-services d)
   (if (desktop? d) (profile-services d) '())))
