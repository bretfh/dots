;;; Sway renders the selected actions. Native layout rules can be included.
(define-module (dots desktop session sway)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (dots desktop theme base)
  #:use-module (dots site input)
  #:use-module (guix gexp)
  #:use-module ((gnu packages) #:select (specification->package))
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (<sway> sway))

(define (sway-appearance theme)
  (define (client state . roles)
    (format #f "client.~a ~a~%" state
            (string-join (map (lambda (role) (theme-color theme role)) roles))))
  (let ((font (theme-fonts theme))
        (shape (theme-shape theme)))
    (string-append
     (format #f "font pango:~a ~a~%" (fonts-sans font) (fonts-size font))
     (format #f "seat * xcursor_theme ~s~%" (theme-cursor theme))
     (format #f "gaps inner ~a~%" (shape-gaps shape))
     (format #f "default_border pixel ~a~%" (shape-border shape))
     (format #f "default_floating_border pixel ~a~%" (shape-border shape))
     ;; Border, background, text, split indicator and child border.
     (client 'focused 'accent 'accent 'accent-fg 'cursor 'accent)
     (client 'focused_inactive 'border 'bg-active 'fg 'border 'border)
     (client 'unfocused 'bg-alt 'bg-inactive 'fg-dim 'bg-alt 'bg-alt)
     (client 'urgent 'red 'bg 'fg 'red 'red))))

(define (sway-keyboard keyboard)
  (string-append
   (format #f "input type:keyboard xkb_layout ~s~%" (keyboard-layout keyboard))
   (if (null? (keyboard-options keyboard)) ""
       (format #f "input type:keyboard xkb_options ~s~%" (keyboard-options-string keyboard)))))

(define (sway-startup c d)
  (let ((view (desktop-for-session d c)))
    (string-append
     (sway-keyboard (desktop-keyboard view))
     (or (and=> (desktop-theme view) sway-appearance) "")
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
  (commands (c d)
    (append (session-utilities "grimshot copy area") (next-method)))
  (session (c d) (specification->package "sway"))
  (packages (c) '("sway" "xorg-server-xwayland" "brightnessctl"
                   "wl-clipboard" "playerctl" "grimshot" "slurp"))
  (reload (c) (and (not (sway-config c)) "swaymsg reload"))
  (quit (c) "swaymsg exit")
  (uses (c d)
    (if (sway-config c) '()
        (map (lambda (row)
               (cons* (first row) (string-append "Mod4" (substring (second row) 3))
                      (cddr row)))
             (desktop-actions (desktop-for-session d c)))))
  (bindings (c d)
    (filter-map (lambda (row) (and (third row) (list (second row) (third row)))) (component-uses c d)))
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
