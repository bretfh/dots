;;; vim -- the fallback editor. The whole ~/.config/vim tree, plugins included,
;;; is curated; nothing is generated from the theme.

(define-module (dots home services vim)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:export (<vim> vim))

(define-component vim <editor>
  (config-files (c desktop)
    `(("vim" ,(desktop-asset desktop "vim/.config/vim" #:recursive? #t)))))
