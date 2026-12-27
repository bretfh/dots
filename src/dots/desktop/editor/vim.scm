;;; Vim opens in the selected terminal.
(define-module (dots desktop editor vim)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots component import)
  #:use-module (dots desktop)
  #:export (<vim> vim))

(define-component vim <editor>
  (inputs (c) (config-inputs c #:layouts '(".config/vim")
           #:files '("vimrc" "gvimrc")
           #:trees (map (lambda (dir) (list dir ".vim" ".lua" "/doc/tags" ".txt" ".dict"))
                        '("after" "autoload" "colors" "ftplugin" "plugin"
                          "syntax" "pack" "indent" "compiler"))))
  (commands (c d)
    (let ((terminal (desktop-external d 'terminal)))
      (list (editor-command c d #:unavailable "Vim needs a terminal."
                           #:requires (if (desktop-session d)
                                         (list (if terminal (symbol->string (component-name terminal))
                                                   "terminal"))
                                         '())))))
  (description (c) "Vim opens in the selected terminal. The site can supply a vimrc and plugins."))

(define-method (open-editor (editor <vim>) terminal)
  "Without a terminal there is no graphical Vim command."
  #f)

(define-method (open-editor (editor <vim>) (terminal <terminal>))
  (string-append (terminal-exec terminal) " " (component-launch editor)))
