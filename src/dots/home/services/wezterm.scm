;;; wezterm -- the fallback terminal. Its config is a curated lua file; the
;;; theme is not generated into it.

(define-module (dots home services wezterm)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:export (<wezterm> wezterm))

(define-component wezterm <terminal>
  ;; wezterm takes the command after `start --', where alacritty takes `-e'.
  (exec-flag (c) "start --")
  (config-files (c desktop)
    `(("wezterm/wezterm.lua"
       ,(desktop-asset desktop "wezterm/.config/wezterm/wezterm.lua")))))
