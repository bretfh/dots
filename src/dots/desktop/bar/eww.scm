(define-module (dots desktop bar eww)
  #:use-module (guix gexp)
  #:use-module (ice-9 format)
  #:use-module (ice-9 textual-ports)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-13)
  #:use-module (gnu services)
  #:use-module (oop goops)
  #:use-module (dots desktop theme base)
  #:use-module (dots config css)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (eww-style
            <eww> eww))

(define (eww-style-overrides theme)
  "Trailing rules appended after the main sheet so the cascade picks them. The
real blur comes from the niri layer-rule on the gtk-layer-shell namespace, so
the bar and the echo are one semitransparent glass wash for that blur to show
through. They are square and seamless (no border, no shadow, no CSS rounding);
the only rounded corner is the inner one, on the accent corner box at the L's
vertex, which carries the digital clock and the system panel."
  (define (c role) (theme-color theme role))
  (define glass (hex->rgba (c 'bg) (shape-opacity (theme-shape theme))))
  `((".bar" (background-color . ,glass) (margin . "0")
            (border . "none") (border-radius . "0") (box-shadow . "none"))
    ;; the echo is its own glass strip, NOT fused to the sidebar: the lead is a
    ;; transparent gap so the sidebar and the echo read as two separate pieces.
    (".echo" (background-color . "transparent") (box-shadow . "none"))
    (".echo-lead" (min-width . "44px") (background-color . "transparent"))
    (".echo-body" (background-color . ,glass))
    (".echo-text" (color . ,(c 'fg)) (font-size . "13px") (padding . "0 12px"))
    (".echo-stat" (color . ,(c 'fg-dim)) (font-size . "12px") (padding . "0 16px 0 8px"))
    ;; ctrl tile: a colourful gradient square in the bottom-left corner gap.
    (".corner-sq" (background-image . ,(string-append
                    "linear-gradient(135deg, " (c 'accent) ", " (c 'magenta) ")"))
                  (min-width . "28px") (min-height . "28px")
                  (border-radius . "9px") (margin . "4px 0 0 0"))
    (".corner-sq .bar-glyph" (color . ,(c 'accent-fg)) (font-size . "15px"))
    (".corner-sq:hover" (background-image . ,(string-append
                    "linear-gradient(135deg, " (c 'magenta) ", " (c 'accent) ")")))))

(define (eww-style theme)
  "Return the eww eww.scss themed from THEME, as CSS over a data description.
Read top-down: tunables, then bar, popups, control panel; the overrides are
appended last so the cascade picks them."
  (define (c role) (theme-color theme role))
  (define mono     (format #f "~s" (fonts-mono (theme-fonts theme))))
  (define cell     "28px")   ; bar icon cell: every clickable icon is this wide
  (define cell-pad "8px 0")  ; ... vertical only; width comes from `cell'
  (define rad      (string-append (number->string (shape-radius (theme-shape theme))) "px"))
  (define op       (shape-opacity (theme-shape theme)))
  (define cell-rad rad)
  (define glyph    "15px")   ; uniform bar glyph size
  (define popup-rad rad)
  (define card-rad  rad)
  (define shadow      "0 2px 6px 2px #0a0a10")
  (define glass       (hex->rgba (c 'bg) op))
  (define glass-card  (hex->rgba (c 'bg-dim) op))
  (define glass-inset (hex->rgba (c 'bg) op))
  (define glass-edge  (string-append "1px solid " (c 'border)))
  (define glass-sh    "0 0 5px 0 #0a0a10")
  (css
   (append
    `(;; reset + global font; transitions on the interactive bits
      ("*" (all . unset) (font-family . ,mono) (font-size . "13px"))
      ("button, eventbox" (transition . "background-color 0.25s, color 0.25s"))

      ;; ---- bar -------------------------------------------------------------
      (".bar" (background-color . ,(c 'bg)) (color . ,(c 'fg))
       (padding . "8px 0 0 0") (margin . "6px")
       (border-radius . ,rad) (box-shadow . ,shadow))

      (".bgroup" (background-color . "transparent")
       (border-radius . ,rad) (padding . "6px 4px"))

      (".viewer, .picker, .launch, .grp-apps .app, .icon, .net, .media, .ctl, .workspaces .ws"
       (background-color . "transparent") (color . ,(c 'fg-alt))
       (min-width . ,cell) (padding . ,cell-pad)
       (border-radius . ,cell-rad) (margin . "3px 0")
       (font-size . ,glyph))
      (".net" (color . ,(c 'cyan)))
      (".ctl" (color . ,(c 'accent)))
      (".viewer .bar-glyph" (margin-right . "2px"))
      (".picker .bar-glyph" (margin-right . "2px"))
      (".launch .bar-glyph" (margin-right . "0px"))
      (".term .bar-glyph" (margin-right . "0px"))
      (".web .bar-glyph" (margin-right . "0px"))
      (".files .bar-glyph" (margin-right . "0px"))
      (".edit .bar-glyph" (margin-right . "0px"))
      (".icon .bar-glyph" (margin-right . "3px"))
      (".media .bar-glyph" (margin-right . "5px"))
      (".net .bar-glyph" (margin-right . "6px"))
      (".ctl .bar-glyph" (margin-right . "4px"))
      (".workspaces .ws .bar-glyph" (margin-left . "2px"))
      (".workspaces .ws.current" (color . ,(c 'accent-fg)) (background-color . ,(c 'accent)))

      (".viewer:hover, .picker:hover, .launch:hover, .grp-apps .app:hover, .icon:hover, .net:hover, .media:hover, .ctl:hover, .clock:hover, .workspaces .ws:hover"
       (background-color . ,(c 'bg-active)) (color . ,(c 'accent-fg)))

      (".clock" (color . ,(c 'fg)) (margin-top . "6px"))
      (".clock .hour" (font-size . "15px") (font-weight . "bold"))
      (".clock .min" (color . ,(c 'fg-dim)) (font-size . "15px"))

      ;; ---- calendar --------------------------------------------------------
      (".cal-box" (background-color . ,glass-card) (border-radius . ,card-rad) (padding . "10px"))
      ("calendar" (color . ,(c 'fg)))
      ("calendar:selected" (background-color . ,(c 'accent)) (color . ,(c 'accent-fg)))

      ;; ---- popup chrome shared by every menu -------------------------------
      (".netmenu" (background-color . ,glass) (color . ,(c 'fg))
       (border . ,glass-edge)
       (border-radius . ,popup-rad) (padding . "8px") (margin . "8px")
       (box-shadow . ,glass-sh) (min-width . "360px"))

      ;; ---- network menu (card style) ---------------------------------------
      (".nm-card" (background-color . ,glass-card) (border-radius . ,card-rad)
       (padding . "12px") (margin . "6px"))
      (".nm-head" (padding . "12px 14px"))
      (".nm-head-ico" (font-size . "22px") (color . ,(c 'accent)) (margin-right . "14px"))
      (".nm-title" (font-size . "17px") (font-weight . "bold") (color . ,(c 'fg)))
      (".nm-sub" (font-size . "13px"))
      (".nm-sub.on" (color . ,(c 'green)))
      (".nm-sub.off" (color . ,(c 'fg-dim)))
      (".nm-list-card" (padding . "6px"))
      (".nm-scroll" (min-height . "14rem"))
      (".nm-row" (background-color . "transparent") (border . "none")
       (box-shadow . "none") (outline . "none")
       (border-radius . ,rad) (padding . "10px 12px") (margin . "2px")
       (transition . "background-color 0.2s"))
      (".nm-row:hover" (background-color . ,(c 'bg-active)))
      (".nm-row.active" (background-color . ,(c 'bg-alt)))
      (".nm-row.sel" (background-color . ,(c 'bg-active))
       (box-shadow . ,(string-append "inset 3px 0 0 0 " (c 'accent))))
      (".nm-sig" (font-size . "14px") (color . ,(c 'fg-dim)))
      (".nm-sig.hi" (color . ,(c 'green)))
      (".nm-sig.mid" (color . ,(c 'yellow)))
      (".nm-sig.lo" (color . ,(c 'red)))
      (".nm-name" (font-size . "14px") (color . ,(c 'fg)))
      (".nm-name.active" (color . ,(c 'green)) (font-weight . "bold"))
      (".nm-lock" (font-size . "12px") (color . ,(c 'fg-dim)))
      (".nm-check" (font-size . "13px") (color . ,(c 'green)))
      (".nm-actions" (padding . "6px 4px 2px 4px"))
      (".nm-btn" (background-color . ,(c 'bg-active)) (color . ,(c 'fg))
       (border . "none") (box-shadow . "none") (outline . "none")
       (padding . "10px 20px") (border-radius . ,rad)
       (transition . "background-color 0.2s, color 0.2s"))
      (".nm-btn:hover" (background-color . ,(c 'bg-alt)))
      (".nm-btn.go" (background-color . ,(c 'accent)) (color . ,(c 'accent-fg)))
      (".nm-btn.no" (color . ,(c 'red)))

      ;; ---- subheader (audio "Output" label) --------------------------------
      (".nm-subhead" (font-size . "13px") (color . ,(c 'fg-dim)) (margin . "2px 4px 8px 4px"))

      ;; ---- sliders shared by the audio + media menus -----------------------
      (".menu-slider trough" (background-color . ,(c 'bg-alt)) (min-height . "8px") (border-radius . "5px"))
      (".menu-slider trough highlight" (background-color . ,(c 'accent)) (border-radius . "5px"))

      ;; ---- audio menu ------------------------------------------------------
      (".audio-mute" (color . ,(c 'cyan)) (font-size . "20px") (padding . "0 4px"))
      (".audio-mute:hover" (color . ,(c 'accent)))
      (".audio-pct" (color . ,(c 'fg-dim)) (min-width . "38px"))

      ;; ---- media player (card vocabulary) ----------------------------------
      (".media-info" (padding . "2px 2px 12px 2px"))
      (".media-art" (min-width . "64px") (min-height . "64px")
       (border-radius . ,rad) (background-size . "cover")
       (background-position . "center") (background-color . ,(c 'bg-active)))
      (".media-art-ico" (font-size . "26px") (color . ,(c 'fg-dim)))
      (".media-title" (font-size . "15px") (font-weight . "bold") (color . ,(c 'fg)))
      (".media-artist" (color . ,(c 'fg-dim)))
      (".media-times" (padding . "6px 2px 2px 2px"))
      (".media-time" (font-size . "11px") (color . ,(c 'fg-dim)))
      (".media-ctrl" (padding . "10px 0 2px 0"))
      (".media-btn" (color . ,(c 'fg)) (font-size . "20px") (padding . "6px"))
      (".media-btn:hover" (color . ,(c 'accent)))
      (".media-none-box" (padding . "8px"))
      (".media-none" (color . ,(c 'fg-dim)) (padding . "14px"))

      ;; ---- control panel: cards (profile / stats / sliders) ----------------
      (".ctlpanel-box" (padding . "4px"))
      (".ctl-card" (background-color . ,glass-card) (border-radius . ,card-rad)
       (padding . "14px") (margin . "6px"))
      (".ctl-profile" (padding . "2px"))
      (".ctl-pfp" (background-color . ,(c 'bg-active)) (border-radius . "100%")
       (min-width . "58px") (min-height . "58px") (margin-right . "16px"))
      (".ctl-pfp-ico" (font-size . "28px") (color . ,(c 'accent)))
      (".ctl-user" (font-size . "24px") (font-weight . "bold") (color . ,(c 'accent)))
      (".ctl-uptime" (color . ,(c 'fg-dim)))
      (".ctl-power" (background-color . ,glass-inset) (border-radius . ,rad)
       (padding . "12px 8px") (margin-top . "14px"))
      (".ctl-power .pw-a" (font-size . "22px") (padding . "4px 12px") (transition . "color 0.25s"))
      (".ctl-power .lock" (color . ,(c 'blue)))
      (".ctl-power .logout" (color . ,(c 'yellow)))
      (".ctl-power .reboot" (color . ,(c 'magenta)))
      (".ctl-power .suspend" (color . ,(c 'cyan)))
      (".ctl-power .off" (color . ,(c 'red)))
      (".ctl-power .pw-a:hover" (color . ,(c 'fg)))
      (".ctl-confirm" (background-color . ,glass-inset) (border-radius . ,rad)
       (padding . "10px 8px") (margin-top . "14px"))
      (".ctl-confirm-lbl" (color . ,(c 'fg)) (font-size . "14px") (font-weight . "bold"))
      (".ctl-cf" (font-size . "18px") (padding . "4px 14px") (transition . "color 0.2s"))
      (".ctl-cf.yes" (color . ,(c 'green)))
      (".ctl-cf.no" (color . ,(c 'red)))
      (".ctl-cf:hover" (color . ,(c 'fg)))

      ;; rings
      (".ctl-rings" (padding . "4px 0"))
      (".ctl-ring-box" (background-color . ,glass-inset) (border-radius . ,rad)
       (padding . "10px 8px") (margin . "0 4px"))
      (".ctl-ring" (background-color . ,(c 'bg-active)) (border-radius . "100px") (margin-top . "4px"))
      (".ctl-ring.cpu" (color . ,(c 'red)))
      (".ctl-ring.ram" (color . ,(c 'blue)))
      (".ctl-ring.disk" (color . ,(c 'green)))
      (".ctl-ring.temp" (color . ,(c 'yellow)))
      (".ctl-ring-ico" (font-size . "18px") (margin . "14px"))
      (".ctl-ring-box.cpu .ctl-ring-ico"  (margin-left . "11px") (margin-right . "17px"))
      (".ctl-ring-box.ram .ctl-ring-ico"  (margin-left . "11px") (margin-right . "17px"))
      (".ctl-ring-box.disk .ctl-ring-ico" (margin-left . "11px") (margin-right . "17px"))
      (".ctl-ring-box.cpu .ctl-ring-ico, .ctl-ring-box.cpu .ctl-ring-lbl" (color . ,(c 'red)))
      (".ctl-ring-box.ram .ctl-ring-ico, .ctl-ring-box.ram .ctl-ring-lbl" (color . ,(c 'blue)))
      (".ctl-ring-box.disk .ctl-ring-ico, .ctl-ring-box.disk .ctl-ring-lbl" (color . ,(c 'green)))
      (".ctl-ring-box.temp .ctl-ring-ico, .ctl-ring-box.temp .ctl-ring-lbl" (color . ,(c 'yellow)))
      (".ctl-ring-lbl" (font-size . "11px") (margin-top . "6px"))
      (".ctl-srow" (padding . "4px 8px"))
      (".ctl-sico.vol" (color . ,(c 'accent)) (font-size . "17px"))
      (".ctl-sico.bri" (color . ,(c 'yellow)) (font-size . "17px"))
      (".ctl-scale trough" (background-color . ,(c 'bg))
       (min-height . "10px") (min-width . "180px") (border-radius . "50px"))
      (".ctl-scale.vol trough highlight" (background-color . ,(c 'accent)) (border-radius . "10px"))
      (".ctl-scale.bri trough highlight" (background-color . ,(c 'yellow)) (border-radius . "10px"))

      ;; ---- echo strip (base; eww-style-overrides restyles it) --------------
      (".echo" (background-color . ,(c 'bg)))
      (".echo-text" (color . ,(c 'fg)) (font-size . "13px") (padding . "0 12px 0 64px")))
    (eww-style-overrides theme))))

;;; Guix links each file separately. Join explicitly ordered widget sources.

(define (slurp path)
  (call-with-input-file path get-string-all))

(define (drop-includes text)
  "Remove `(include ...)' lines"
  (string-join
   (remove (lambda (line) (string-prefix? "(include" (string-trim line)))
           (string-split text #\newline))
   "\n"))

(define %widget-modules
  '("eww.yuck" "bar.yuck" "network.yuck" "audio.yuck"
    "media.yuck" "control.yuck" "echo.yuck"))

(define %widget-files '("broker.bb" "menu-toggle" "brightness-set"))

(define %widget-tools
  '("babashka" "brightnessctl" "ddcutil" "font-nerd-symbols" "network-manager"
    "playerctl" "pulseaudio" "xdg-utils" "gtk+:bin" "xdotool" "xprop"))

(define (widget-file name)
  (or (and=> (search-path %load-path (string-append "dots/desktop/bar/eww/" name))
             canonicalize-path)
      (error "missing Eww widget file" name)))

(define (combined-yuck d modules)
  "Use the bundled panel unless the site supplies its own ordered modules."
  (string-join
   (map (lambda (name)
          (drop-includes
           (slurp (if modules
                      (string-append (desktop-assets d) "/eww/" name)
                      (widget-file name)))))
        (or modules %widget-modules))
   "\n"))

(define (session-vars-yuck uses)
  (string-join
   (map (lambda (use)
          (let ((role (car use)))
            (format #f "(defvar cmd-~a ~s)"
                    (if (eq? role 'compositor) 'quit role) (or (third use) ""))))
        uses)
   "\n"))

(define-component eww <bar>
  #:slots ((modules #:init-keyword #:modules #:init-value #f #:getter widget-sources)
           (assets #:init-keyword #:assets #:init-value '() #:getter widget-assets)
           (tools #:init-keyword #:tools #:init-value '() #:getter widget-tools)
           (startup #:init-keyword #:startup #:init-value #f #:getter widget-start)
           (services #:init-keyword #:services #:init-value '() #:getter widget-services)
           (style #:init-keyword #:style #:init-value eww-style #:getter widget-style))
  (description (c) "Eww provides a themed panel with session, audio, network and media controls.")
  (packages (c)
    (append (list "eww") (widget-tools c)
            (if (widget-sources c) '() %widget-tools)))
  (uses (c d)
    (list (list 'terminal "Terminal button" (and=> (desktop-external d 'terminal) component-launch) 'open-terminal)
          (list 'picker "Applications button" (desktop-picker-launch d) 'pick-application)
          (list 'editor "Editor button" (desktop-editor-launch d) 'open-editor)
          (list 'lock "Lock button" (and=> (desktop-external d 'lock) component-command) 'lock-screen)
          (list 'compositor "Quit button" (and=> (desktop-compositor d) component-quit) 'quit-session)))
  (launch (c)
    (or (widget-start c)
        (if (widget-sources c) "eww open bar" "eww open-many echo bar")))
  (reload (c) "eww reload")
  (services (c d)
    (if (any (lambda (s) (eq? c (desktop-provider d 'bar #:session s)))
             (desktop-compositors d))
        (widget-services c) '()))
  (config-files (c d)
    (define (asset name)
      (let ((path (string-append "eww/" name)))
        (list path (desktop-asset d path))))
    (append
     (map asset (widget-assets c))
     (if (widget-sources c) '()
         (map (lambda (name)
                (list (string-append "eww/" name) (local-file (widget-file name))))
              %widget-files))
     (if (and (widget-style c) (desktop-theme d))
         (list (list "eww/eww.scss"
                     (plain-file "eww.scss" ((widget-style c) (desktop-theme d))))) '())
     (list (list "eww/eww.yuck"
                 (plain-file "eww.yuck"
                   (string-append (session-vars-yuck (bar-actions c d)) "\n"
                                  (combined-yuck d (widget-sources c)))))))))
