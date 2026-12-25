;;; gtklock (session lockscreen) themed from a <theme>: a glib-keyfile config
;;; (config.ini, [main]), a GTK stylesheet (style.css), and a launch wrapper
;;; that blurs and dims the live wallpaper into a cache image and hands it to
;;; gtklock as the background, so the lock is the same frosted glass as the
;;; rest of the desktop. Returns home-xdg-configuration-files entries.

(define-module (dots desktop lock gtklock)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module ((guix packages) #:select (package-source))
  #:use-module ((gnu packages) #:select (specification->package))
  #:use-module (dots desktop theme base)
  #:use-module (dots config ini)
  #:use-module (dots config css)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (gtklock-config
            gtklock-style
            gtklock-lock
            <gtklock> gtklock))

(define (gtklock-config)
  "Return the gtklock config.ini contents.  Nothing here is themed -- the
palette lands in style.css."
  (ini
   `((main (time-format . "%H:%M")
           (date-format . "%A, %B %-d")))))

(define (gtklock-style theme)
  "Return the gtklock style.css themed from THEME.  The window background is the
blurred wallpaper (set by the launch wrapper); the panel is the shared glass."
  (define (c role) (theme-color theme role))
  (define shape (theme-shape theme))
  (define rad   (string-append (number->string (shape-radius shape)) "px"))
  (define mono  (fonts-mono (theme-fonts theme)))
  (define glass (hex->rgba (c 'bg-dim) (shape-opacity shape)))
  (css
   `(("window" (font-family . ,(string-append "\"" mono "\"")))
     ("#window-box" (background-color . ,glass) (border-radius . ,rad)
                    (border-width . "1px") (border-style . "solid")
                    (border-color . ,(c 'border))
                    (padding . "24px"))
     ("#clock-label" (color . ,(c 'fg)) (font-size . "76px") (font-weight . "bold"))
     ("#date-label"  (color . ,(c 'fg-dim)) (font-size . "22px") (margin-bottom . "28px"))
     ("#input-field" (background-color . ,(c 'bg-alt)) (color . ,(c 'fg))
                     (border-width . "1px") (border-style . "solid")
                     (border-color . ,(c 'border))
                     (border-radius . ,rad) (padding . "10px 16px")
                     (margin-top . "24px") (min-width . "160px"))
     ("#input-field:focus" (border-color . ,(c 'accent)))
     ("#unlock-button" (background-color . ,(c 'accent)) (color . ,(c 'accent-fg))
                       (border-radius . ,rad) (padding . "10px 18px") (margin-top . "12px"))
     ("#error-label, #warning-label" (color . ,(c 'red))))))

(define (gtklock-layout)
  ;; GTK's widget margin and width request apply in addition to CSS. The
  ;; upstream 100px margins and 380px entry force an oversized lock surface
  ;; on small outputs. Preserve the packaged layout and let GTK size it.
  (let ((source (package-source (specification->package "gtklock"))))
    (computed-file
     "gtklock.ui"
     (with-imported-modules '((guix build utils))
       #~(begin
           (use-modules (guix build utils))
           (copy-file (string-append #$source "/res/gtklock.ui") #$output)
           (chmod #$output #o644)
           (substitute* #$output
             (("<property name=\"(margin|width-request)\">[0-9]+</property>") "")))))))

;; POSIX sh: blur+dim the live wallpaper, exec gtklock with it as background.
(define gtklock-lock
  "#!/bin/sh
layout=\"$HOME/.config/gtklock/layout.ui\"
style=\"$HOME/.config/gtklock/style.css\"
state=\"${XDG_RUNTIME_DIR:?}/dots-wallpaper-${WAYLAND_DISPLAY:?}\"
out=\"$state-lock.png\"
bg=
if [ -r \"$state.image\" ]; then read -r bg < \"$state.image\"; fi
if [ -n \"$bg\" ] && command -v convert >/dev/null 2>&1; then
  convert \"$bg\" -resize 60% -blur 0x16 -fill black -colorize 30% \"$out\" 2>/dev/null
fi
if [ -f \"$out\" ]; then exec gtklock -x \"$layout\" -s \"$style\" -b \"$out\" \"$@\"; fi
exec gtklock -x \"$layout\" -s \"$style\" \"$@\"
")

(define-component gtklock <lock>
  (description (c) "The lock command uses the desktop theme and authenticates through the gtklock PAM service.")
  (pam (c) '("gtklock"))
  ;; What another component runs to lock the session -- the wrapper, not the
  ;; binary, so the blurred-wallpaper background comes along.
  (command (c) "sh ~/.config/gtklock/lock -d")
  (config-files (c desktop)
    `(("gtklock/config.ini" ,(plain-file "gtklock-config.ini" (gtklock-config)))
      ("gtklock/layout.ui" ,(gtklock-layout))
      ("gtklock/style.css"  ,(plain-file "gtklock-style.css"
                                         (gtklock-style (desktop-theme desktop))))
      ("gtklock/lock"       ,(plain-file "gtklock-lock" gtklock-lock)))))
