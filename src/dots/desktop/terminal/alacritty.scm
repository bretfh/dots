;;; alacritty config generated from a <theme>: the full 16-colour ANSI
;;; palette plus primary background/foreground, cursor, and the theme's
;;; mono font. Returns home-xdg-configuration-files entries.

(define-module (dots desktop terminal alacritty)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-13)
  #:use-module (srfi srfi-14)
  #:use-module (ice-9 format)
  #:use-module (guix gexp)
  #:use-module (dots desktop theme base)
  #:use-module (dots config toml)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (alacritty-config
            <alacritty> alacritty))

(define (alacritty-colors theme)
  (define (c role) (theme-color theme role))
  `((colors.primary (background . ,(theme-color-or theme 'console 'bg))
                     (foreground . ,(theme-color-or theme 'console-fg 'fg)))
     (colors.cursor  (text . ,(theme-color-or theme 'console 'bg)) (cursor . ,(c 'cursor)))
     (colors.normal  (black . ,(c 'black)) (red . ,(c 'red))
                     (green . ,(c 'green)) (yellow . ,(c 'yellow))
                     (blue . ,(c 'blue)) (magenta . ,(c 'magenta))
                     (cyan . ,(c 'cyan)) (white . ,(c 'white)))
     (colors.bright  (black . ,(c 'bright-black)) (red . ,(c 'bright-red))
                     (green . ,(c 'bright-green)) (yellow . ,(c 'bright-yellow))
                     (blue . ,(c 'bright-blue)) (magenta . ,(c 'bright-magenta))
                     (cyan . ,(c 'bright-cyan)) (white . ,(c 'bright-white)))))

(define (alacritty-config theme)
  "Return the alacritty.toml contents themed from THEME."
  (define font (theme-fonts theme))
  (toml
   (append `((font        (size . ,(fonts-size font)))
             (font.normal (family . ,(fonts-mono font))))
           (alacritty-colors theme))))

(define (alacritty-options theme)
  (append-map (lambda (table)
                (map (lambda (kv)
                       (format #f "'~a.~a=\"~a\"'" (car table) (car kv) (cdr kv)))
                     (cdr table)))
              (alacritty-colors theme)))

(define (terminal-file c)
  (let ((name (symbol->string (component-name c))))
    (unless (and (positive? (string-length name))
                 (string-every (char-set-union char-set:letter+digit (char-set #\- #\_)) name))
      (error "invalid terminal instance name" name))
    (string-append "alacritty/" name ".toml")))

(define-component alacritty <terminal>
  (description (c) "Alacritty uses the shared theme and runs commands with -e. Each named instance has its own TOML file.")
  (launch (c)
    (if (eq? (component-name c) 'alacritty) "alacritty"
        (string-append "alacritty --config-file ~/.config/" (terminal-file c))))
  ;; `alacritty -e CMD' is how a picker hands a command to this terminal.
  (exec-flag (c) "-e")
  (retint (c desktop)
    (string-append
     "for s in \"$XDG_RUNTIME_DIR\"/Alacritty-*.sock; do "
     "[ -S \"$s\" ] && alacritty msg -s \"$s\" config -w -1 "
     (string-join (alacritty-options (desktop-theme desktop)) " ")
     "; done"))
  (config-files (c desktop)
    `((,(terminal-file c)
       ,(plain-file "alacritty.toml"
                    (alacritty-config (desktop-theme desktop)))))))
