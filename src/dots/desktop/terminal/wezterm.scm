;;; wezterm -- an alternative terminal. Its config is a curated lua file; the
;;; theme is not generated into it.

(define-module (dots desktop terminal wezterm)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots component import)
  #:use-module (dots desktop)
  #:export (<wezterm> wezterm))

(define-component wezterm <terminal>
  (inputs (c) (config-inputs c #:layouts '(".config/wezterm")
           #:files '("wezterm.lua")))
  (description (c) "WezTerm uses wezterm.lua from the site and runs commands with wezterm start --.")
  ;; wezterm takes the command after `start --', where alacritty takes `-e'.
  (launch (c)
    (if (eq? (component-name c) 'wezterm) "wezterm"
        (string-append "wezterm --config-file ~/.config/"
                       (component-directory c) "/wezterm.lua")))
  (exec-flag (c) "start --"))
