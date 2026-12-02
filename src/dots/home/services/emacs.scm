(define-module (dots home services emacs)
  #:use-module (oop goops)
  #:use-module (gnu)
  #:use-module (gnu home)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu services shepherd)
  #:use-module (guix gexp)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages aspell)
  #:use-module (gnu packages gnupg)
  #:use-module (gnu packages lisp-xyz)
  #:use-module (gnu packages python-xyz)
  #:use-module (gnu packages emacs)
  #:use-module (gnu packages emacs-xyz)
  #:use-module (dots packages emacs)
  #:use-module (dots core)
  #:use-module (dots theme base)
  #:use-module (dots desktop)
  #:export (home-emacs-config-service-type
            <emacs> emacs))

(define (home-emacs-config-profile-service config)
  (list emacs-pgtk
        emacs-geiser
        emacs-geiser-guile
        emacs-geiser-hoot
        ;; UI Enhancements
        emacs-ef-themes
        emacs-doom-themes
        emacs-catppuccin-theme
        emacs-which-key
        emacs-which-key-posframe
        emacs-posframe
        emacs-doom-modeline
        emacs-hide-mode-line
        emacs-kind-icon
        emacs-nerd-icons
        emacs-fontaine
        emacs-pulsar
        emacs-colorful-mode
        ;; Completion
        emacs-vertico           ; elpaca HEAD breaks (set-local …); use Guix 2.8
        emacs-consult           ; embark-consult needs consult >= 3.2
        emacs-orderless
        emacs-marginalia
        emacs-corfu              ; elpaca HEAD has same set-local bug as vertico
        emacs-cape
        emacs-vertico-posframe
        emacs-embark                    ; bundles embark-consult + embark-org
        ;; Evil & Window Management
        emacs-evil
        emacs-evil-collection
        emacs-undo-fu
        emacs-undo-fu-session
        emacs-vundo
        ;; File Management
        emacs-dirvish
        ;; Development Tools
        emacs-magit
        emacs-transient
        emacs-diff-hl
        emacs-apheleia
        emacs-treesit-auto
        emacs-dtrt-indent
        emacs-suggest
        emacs-eros
        emacs-eval-sexp-fu
        emacs-cider-eval-sexp-fu
        emacs-jinx
        emacs-outli
        emacs-guix
        emacs-eat
        emacs-lispy
        emacs-lispyville
        emacs-keycast
        emacs-gptel
        emacs-mcp
        emacs-git-gutter
        emacs-git-gutter-fringe
        emacs-arei
        ;; Programming Language Support
        emacs-rustic
        emacs-go-mode
        emacs-lua-mode
        emacs-fennel-mode
        emacs-terraform-mode
        emacs-cider
        emacs-web-mode
        emacs-nix-mode
        emacs-ansible
        emacs-flymake-collection
        emacs-rainbow-delimiters
        emacs-ligature
        emacs-highlight
        emacs-highlight-symbol
        emacs-highlight-sexp
        emacs-highlight-numbers
        emacs-highlight-escape-sequences
        emacs-highlight-quoted
        emacs-highlight-defined
        emacs-sly
        emacs-sly-asdf
        emacs-org
        emacs-emms))
;;	emacs-super-save))

(define (home-emacs-daemon-shepherd-service config)
  "Run Emacs as a daemon.

pgtk Emacs needs a Wayland display AT START to create GUI frames later -- a
headless start leaves emacsclient -c failing with Gtk-CRITICAL and no window.
The home shepherd's own environment has no WAYLAND_DISPLAY, so the start
wrapper discovers the live Wayland socket in XDG_RUNTIME_DIR and exports it
before launching.  It also removes any stale server socket so a restart never
fails with \"another instance is running\".  The niri session runs
`herd restart emacs-daemon' at startup so the daemon (re)binds to whatever
display the current session has. This allows Emacs to survive logout/login."
  (list
   (shepherd-service
    (provision '(emacs-daemon))
    (documentation "Emacs daemon (server) for emacsclient and EMMS.")
    (start #~(make-forkexec-constructor
              (list #$(file-append bash "/bin/bash") "-c"
                    (string-append
                     "for s in \"$XDG_RUNTIME_DIR\"/wayland-[0-9]*; do "
                     "case \"$s\" in *.lock) ;; "
                     "*) export WAYLAND_DISPLAY=${s##*/}; break ;; esac; done; "
                     "rm -f \"$XDG_RUNTIME_DIR/emacs/server\" 2>/dev/null; "
                     "exec " #$(file-append emacs-pgtk "/bin/emacs")
                     " --init-directory=\"${XDG_CONFIG_HOME:-$HOME/.config}/emacs\""
                     " --fg-daemon"))
              #:log-file (string-append
                          (or (getenv "XDG_STATE_HOME")
                              (string-append (getenv "HOME") "/.local/state"))
                          "/emacs-daemon.log")))
    (stop #~(make-kill-destructor))
    (respawn? #t))))

(define home-emacs-config-service-type
  (service-type
   (name 'home-emacs-config)
   (description "A service for configuring Emacs.")
   (extensions
    (list (service-extension
           home-profile-service-type
           home-emacs-config-profile-service)
          (service-extension
           home-shepherd-service-type
           home-emacs-daemon-shepherd-service)))
   (default-value #t)))


;;; the component

(define (emacs-theme-el desktop)
  (let ((name (theme-emacs (desktop-theme desktop))))
    (plain-file "emacs-theme.el"
                (string-append "(unless (memq '" name " custom-enabled-themes)\n"
                               "  (mapc #'disable-theme custom-enabled-themes)\n"
                               "  (load-theme '" name " t))\n"))))

(define-component emacs <editor>
  ;; emacs-pgtk comes from the service's profile extension above, not the
  ;; package list.
  (packages (c) '())
  ;; A window from the running daemon -- never a competing instance.
  (launch (c) "emacsclient -c")
  ;; $EDITOR: a frame in the terminal that spawned it.
  (command (c) "emacsclient -t")
  ;; pgtk emacs needs a live wayland display to make gui frames, and the home
  ;; shepherd outlives the session. Rebinding the daemon to the new display is
  ;; emacs's own session startup, not something the compositor should know.
  (autostart (c desktop) "herd restart emacs-daemon")
  (retint (c desktop)
    "emacsclient -e \"(load (locate-user-emacs-file \\\"theme\\\") nil t)\" >/dev/null")
  ;; The pgtk tool-bar widget is named "emacs-toolbar"; pin it to the theme bg
  ;; so its SVG icons blend in. Carried here so the GTK sheet names no program.
  (gtk-css (c) "#emacs-toolbar { background-color: @theme_bg_color; }")
  (services (c desktop) (list (service home-emacs-config-service-type)))
  (config-files (c desktop)
    `(("emacs/early-init.el" ,(desktop-asset desktop "emacs/early-init.el"))
      ("emacs/init.el"       ,(desktop-asset desktop "emacs/init.el"))
      ("emacs/theme.el"      ,(emacs-theme-el desktop)))))
