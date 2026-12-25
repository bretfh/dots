;;; Sway renders the selected actions. Native layout rules can be included.
(define-module (dots desktop session sway)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (guix gexp)
  #:use-module ((gnu packages) #:select (specification->package))
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (<sway> sway))

(define (sway-startup c d)
  (let ((view (desktop-for-session d c)))
    (string-append
     "exec dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP="
     (desktop-xdg-name view) "\n"
     (if (desktop-external view 'wallpaper) "swaybg_command -\n" "")
     (string-concatenate
      (map (lambda (cmd) (string-append "exec " cmd "\n"))
           (desktop-autostarts view)))
     (string-concatenate
      (map (lambda (binding)
             (string-append "bindsym " (first binding) " exec " (second binding) "\n"))
           (component-bindings c view))))))

(define-component sway <compositor>
  #:slots ((include #:init-keyword #:include #:init-value #f #:getter sway-include)
           (config #:init-keyword #:config #:init-value #f #:getter sway-config))
  (description (c)
    (if (sway-config c) "The native Sway file owns all startup and bindings."
        "Sway starts the selected components and binds terminal, picker, editor and lock."))
  (session (c d) (specification->package "sway"))
  (packages (c) '("sway" "xorg-server-xwayland"))
  (quit (c) "swaymsg exit")
  (uses (c d)
    (if (sway-config c) '()
        (map (lambda (row)
               (list (first row) (string-append "Mod4" (substring (second row) 3))
                     (third row)))
             (desktop-actions (desktop-for-session d c)))))
  (bindings (c d)
    (filter-map (lambda (row) (and (third row) (cdr row))) (component-uses c d)))
  (config-files (c d)
    (when (and (sway-include c) (sway-config c))
      (error "Sway accepts either #:include or #:config"))
    (cond ((sway-config c)
           (list (list "sway/config" (desktop-asset d (sway-config c)))))
          ((sway-include c)
           (list (list "sway/config"
                       (plain-file "sway-config"
                                   (string-append (sway-startup c d)
                                                  "include ~/.config/sway/layout\n")))
                 (list "sway/layout" (desktop-asset d (sway-include c)))))
          (else (list (list "sway/config" (plain-file "sway-config" (sway-startup c d))))))))

(define-method (session-start (s <sway>) (c <component>) d)
  (and (not (sway-config s)) (next-method)))
