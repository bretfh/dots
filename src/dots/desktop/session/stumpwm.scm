;;; StumpWM is an X11 session. Share the editor, terminal, theme and actions
;;; with Wayland logins, translating only the providers tied to a display API.
(define-module (dots desktop session stumpwm)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (dots command)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module (dots desktop theme base)
  #:use-module (dots desktop bar waybar)
  #:use-module (dots desktop picker fuzzel)
  #:use-module (dots desktop picker wofi)
  #:use-module (dots desktop notifier mako)
  #:use-module (dots desktop lock gtklock)
  #:use-module (dots desktop idler swayidle)
  #:use-module (dots desktop wallpaper swaybg)
  #:use-module (dots packages x11-wm stumpwm)
  #:export (stumpwm <stumpwm> rofi dunst i3lock xss-lock))

(define-component rofi <picker>
  (description (c) "Launch desktop entries and search Dots commands on X11.")
  (launch (c) "rofi -show drun")
  (commands (c d)
    (cons (command #:name 'pick-command #:description "Search commands in this session."
                   #:command "dots-home menu | rofi -dmenu | dots-home choose")
          (next-method))))

(define-component dunst <notifier>
  (description (c) "Display notifications on X11.")
  (packages (c) '("dunst" "libnotify")))

(define-component i3lock <lock>
  (pam (c) '("i3lock"))
  (description (c) "Lock the X11 display."))

(define-component xss-lock <idle>
  (description (c) "Lock when the X screensaver activates or the system suspends.")
  (autostart (c d)
    (and (is-a? (desktop-external d 'lock) <i3lock>)
         "xss-lock -- i3lock --nofork")))

(define-component stumpwm-mode-line <bar>
  (description (c) "Show StumpWM's built-in mode line using the shared colors.")
  (packages (c) '())
  (autostart (c d) #f))

(define (stump-key chord)
  (string-join
   (map (lambda (key)
          (cond ((string=? key "Mod") "s")
                ((string=? key "Shift") "S")
                ((string=? key "Ctrl") "C")
                ((string=? key "Alt") "M")
                ((= (string-length key) 1) (string-downcase key))
                (else key)))
        (string-split chord #\+)) "-"))

(define (stump-config c d)
  (define view (desktop-for-session d c))
  (define theme (desktop-theme view))
  (call-with-output-string
    (lambda (out)
      (display "(in-package :stumpwm)\n" out)
      (when theme
        (format out "(setf *mode-line-background-colors* ~s *mode-line-foreground-colors* ~s)~%"
                (theme-color theme 'bg) (theme-color theme 'fg))
        (format out "(set-focus-color ~s)~%" (theme-color theme 'accent)))
      (when (eq? stumpwm-mode-line (desktop-provider view 'bar))
        (display "(enable-mode-line (current-screen) (current-head) t)\n" out))
      (for-each
       (lambda (row)
         (format out "(define-key *top-map* (kbd ~s) ~s)~%"
                 (first row) (string-append "exec " (second row))))
       (component-bindings c view))
      (for-each (lambda (cmd) (format out "(run-shell-command ~s)~%" cmd))
                (desktop-autostarts view)))))

(define-component stumpwm <session>
  #:slots ((extensions #:init-keyword #:extensions #:init-value '() #:getter stump-extensions))
  (description (c) "Common Lisp X11 session with a native mode line and shared desktop shortcuts.")
  (commands (c d)
    (append (session-utilities "scrot --select - | xclip -selection clipboard -t image/png -i") (next-method)))
  (session (c d) stumpwm-dev+servers)
  (session-type (c) 'x11)
  (packages (c)
    (append (list stumpwm-dev+servers "sbcl" "xinit" "xclip" "scrot" "playerctl")
            (map (lambda (name)
                   (string-append "sbcl-stumpwm-" (symbol->string name)))
                 (stump-extensions c))))
  (uses (c d)
    (map (lambda (row) (cons* (first row) (stump-key (second row)) (cddr row)))
         (desktop-actions (desktop-for-session d c))))
  (bindings (c d)
    (filter-map (lambda (row) (and (third row) (list (second row) (third row))))
                (component-uses c d)))
  (config-files (c d)
    (list (list "stumpwm/init.lisp" (plain-file "init.lisp" (stump-config c d)))))
  (home-files (c d)
    (list (list ".stumpwmrc" (plain-file "stumpwmrc"
              "(load (uiop:xdg-config-home #p\"stumpwm/init.lisp\"))\n")))))

;; An explicitly selected local provider takes precedence over adaptation.
(define-syntax-rule (x11-provider class value)
  (define-method (session-component (s <stumpwm>) role (shared class))
    (if (assq role (session-components s)) (next-method) value)))

(x11-provider <waybar> stumpwm-mode-line)
(x11-provider <fuzzel> rofi)
(x11-provider <wofi> rofi)
(x11-provider <mako> dunst)
(x11-provider <gtklock> i3lock)
(x11-provider <swayidle> xss-lock)
(x11-provider <swaybg> #f)
