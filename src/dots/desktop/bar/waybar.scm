(define-module (dots desktop bar waybar)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (ice-9 format)
  #:use-module (dots desktop theme base)
  #:use-module (dots config css)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (waybar-style
            <waybar> waybar))

(define (waybar-style theme)
  (define (c role) (theme-color theme role))
  (define radpx (string-append (number->string (shape-radius (theme-shape theme))) "px"))
  (css
   `(("*" (font-family . ,(format #f "~s, monospace" (fonts-mono (theme-fonts theme))))
      (font-size . "14px"))
     ("window#waybar" (background-color . ,(c 'bg)) (color . ,(c 'fg))
      (transition . "background-color 0.2s"))
     ("#workspaces button" (background-color . ,(c 'bg-alt)) (color . ,(c 'fg))
      (padding . "0 10px") (margin . "4px 2px") (border-radius . ,radpx))
     ("#workspaces button.focused, #workspaces button.active"
      (background-color . ,(c 'accent)) (color . ,(c 'accent-fg)))
     ("#workspaces button:hover"
      (background-color . ,(c 'bg-active)) (color . ,(c 'bright-white)))
     ("#clock, #battery" (background-color . ,(c 'bg-alt)) (color . ,(c 'green))
      (padding . "0 10px") (border-radius . ,radpx))
     ("#pulseaudio" (background-color . ,(c 'bg-alt)) (color . ,(c 'yellow))
      (padding . "0 10px") (border-radius . ,radpx))
     ("#network" (background-color . ,(c 'bg-alt)) (color . ,(c 'cyan))
      (padding . "0 10px") (border-radius . ,radpx))
     ("#battery.charging" (color . ,(c 'bright-green)))
     ("#battery.critical:not(.charging)"
      (background-color . ,(c 'red)) (color . ,(c 'bright-white))))))

(define-component waybar <bar>
  #:slots ((layout #:init-keyword #:layout #:init-value #f #:getter waybar-layout))
  ;; SIGUSR2 asks Waybar to re-read its stylesheet after a live theme switch.
  (packages (c) (cons "procps" (next-method)))
  (retint (c desktop) "pkill -USR2 -u \"$(id -u)\" -x waybar")
  (description (c)
    (if (waybar-layout c)
        (string-append "Waybar reads its layout from " (waybar-layout c) ".")
        "Waybar shows a clock, network status and battery level."))
  (config-files (c desktop)
    `(("waybar/config"
       ,(if (waybar-layout c)
            (desktop-asset desktop (waybar-layout c))
            (plain-file "waybar.json"
                        "{\"modules-center\":[\"clock\"],\"modules-right\":[\"network\",\"battery\"]}\n")))
      ("waybar/style.css"
       ,(plain-file "waybar-style.css" (waybar-style (desktop-theme desktop)))))))
