;;; fuzzel (application picker / dmenu) config generated from a <theme>. fuzzel
;;; uses an INI file with RRGGBBAA colours; the palette and mono font are
;;; injected from the theme. Returns home-xdg-configuration-files entries.

(define-module (dots desktop picker fuzzel)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (ice-9 format)
  #:use-module (dots desktop theme base)
  #:use-module (dots config ini)
  #:use-module (dots command)
  #:use-module (dots component)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots desktop)
  #:export (fuzzel-config
            <fuzzel> fuzzel))

(define* (fuzzel-config theme #:key terminal)
  "Return the fuzzel.ini contents themed from THEME.  TERMINAL is the command
that runs a program in a terminal, e.g. \"alacritty -e\"."
  (define (rgba role alpha)
    (string-append (substring (theme-color theme role) 1) alpha))
  (define font (theme-fonts theme))
  (define shape (theme-shape theme))
  (ini
   `((main (font . ,(format #f "~a:size=~a" (fonts-mono font) (fonts-size font)))
           (prompt . "\"  \"")
           (width . 32)
           (lines . 12)
           (layer . overlay)
           ,@(if terminal `((terminal . ,terminal)) '()))
     (colors (background . ,(rgba 'bg (alpha-hex (shape-opacity shape))))
             (text . ,(rgba 'fg "ff"))
             (prompt . ,(rgba 'accent "ff"))
             (placeholder . ,(rgba 'fg-dim "ff"))
             (input . ,(rgba 'fg "ff"))
             (match . ,(rgba 'cyan "ff"))
             (selection . ,(rgba 'accent "ff"))
             (selection-text . ,(rgba 'accent-fg "ff"))
             (selection-match . ,(rgba 'accent-fg "ff"))
             (counter . ,(rgba 'fg-dim "ff"))
             (border . ,(rgba 'border "ff")))
     (border (width . ,(shape-border shape))
             (radius . ,(shape-radius shape))))))

(define-component fuzzel <picker>
  (commands (c d)
    (list (command #:name 'pick-command #:description "Search commands in this session."
                   #:command "dots-home menu | fuzzel --dmenu | dots-home choose")
          ;; A single theme file serves all sessions. Supply the terminal
          ;; at invocation time, including when the picker runs from a bar.
          (picker-command
           (let ((terminal (action-command (component-uses c d) 'terminal)))
             (if terminal
                 (string-append (component-launch c) " --terminal " (shell-word terminal))
                 (component-launch c))))))
  (description (c) "Fuzzel launches desktop entries and uses the selected terminal for text applications.")
  (uses (c d) (list (list 'terminal "Run a terminal application" (desktop-terminal-exec d))))
  (layers (c)
    '(("launcher" (radius . 0) (blur? . #t))))
  (config-files (c desktop)
    `(("fuzzel/fuzzel.ini"
       ,(plain-file "fuzzel.ini"
                    (fuzzel-config (desktop-theme desktop)))))))
