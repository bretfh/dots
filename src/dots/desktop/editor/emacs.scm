(define-module (dots desktop editor emacs)
  #:use-module (oop goops)
  #:use-module (gnu)
  #:use-module (gnu home)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu services shepherd)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix build-system trivial)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages emacs)
  #:use-module (dots component)
  #:use-module (dots component import)
  #:use-module (dots desktop theme base)
  #:use-module (dots desktop)
  #:export (<emacs> emacs vanilla-emacs))

;; Use the normal site default search path. No generation owns a user's
;; init.el, and emacs -Q still works. Package only the readable Lisp file.
(define emacs-starter
  (package
    (name "emacs-dots-starter")
    (version "1")
    (source (local-file (search-path %load-path "dots/desktop/editor/dots-starter.el")))
    (build-system trivial-build-system)
    (arguments
     (list #:modules '((guix build utils))
           #:builder
           #~(begin
               (use-modules (guix build utils))
               (let ((dir (string-append #$output "/share/emacs/site-lisp")))
                 (mkdir-p dir)
                 (copy-file #$source (string-append dir "/dots-starter.el"))
                 (call-with-output-file (string-append dir "/default.el")
                   (lambda (port)
                     (display "(unless (or (and user-init-file (file-exists-p user-init-file))
            (file-exists-p (expand-file-name \"early-init.el\" user-emacs-directory)))
  (load \"dots-starter\" nil t))
" port)))))))
    (home-page "https://github.com/bretfh/dots")
    (synopsis "First Emacs session for Dots")
    (description "Enable built-in editing aids and offer a welcome page when no init exists.")
    (license #f)))

(define (home-emacs-daemon-shepherd-service package)
  "Run one user daemon. The most recent graphical login names its display
explicitly so a second compositor cannot send frames to the first socket."
  (list
   (shepherd-service
    (provision '(emacs-daemon))
    (documentation "Emacs daemon (server) for emacsclient and EMMS.")
    (start #~(make-forkexec-constructor
              (list #$(file-append bash "/bin/bash") "-c"
                    (string-append
                     "state=$XDG_RUNTIME_DIR/dots-emacs-display; "
                     "if test -r \"$state\" && read -r display < \"$state\" "
                     "&& test -S \"$XDG_RUNTIME_DIR/$display\"; then "
                     "export WAYLAND_DISPLAY=$display; fi; "
                     "rm -f \"$XDG_RUNTIME_DIR/emacs/server\" 2>/dev/null; "
                     "exec " #$(file-append package "/bin/emacs")
                     " --init-directory=\"${XDG_CONFIG_HOME:-$HOME/.config}/emacs\""
                     " --fg-daemon"))
              #:log-file (string-append
                          (or (getenv "XDG_STATE_HOME")
                              (string-append (getenv "HOME") "/.local/state"))
                          "/emacs-daemon.log")))
    (stop #~(make-kill-destructor))
    (respawn? #t))))

(define (emacs-theme-el desktop)
  (let ((name (theme-emacs (desktop-theme desktop))))
    (plain-file "emacs-theme.el"
                (string-append "(unless (memq '" name " custom-enabled-themes)\n"
                               "  (mapc #'disable-theme custom-enabled-themes)\n"
                               "  (load-theme '" name " t))\n"))))

(define-component emacs <editor>
  #:slots ((package #:init-keyword #:package #:init-value emacs-pgtk #:getter editor-package)
           (starter? #:init-keyword #:starter? #:init-value #t #:getter starter?)
           (daemon? #:init-keyword #:daemon? #:init-value #f #:getter daemon?)
           (theme? #:init-keyword #:theme? #:init-value #f #:getter themed?)
           (extensions #:init-keyword #:extensions #:init-value '() #:getter extensions)
           (grammars #:init-keyword #:grammars #:init-value '() #:getter grammars)
           (tools #:init-keyword #:tools #:init-value '() #:getter tools))
  (inputs (c) (config-inputs c #:files '("early-init.el" "init.el" "theme.el")
                             #:trees '(("lisp" ".el"))))
  (description (c)
    (if (daemon? c) "Open frames on the user's Emacs daemon." "Open files in Emacs."))
  (commands (c d)
    (list (editor-intent c d #:requires (if (daemon? c) '("emacs-daemon") '()))))
  (packages (c)
    (append (list (editor-package c)) (extensions c) (tools c)
            (if (null? (grammars c)) '()
                (cons "tree-sitter"
                      (map (lambda (lang) (string-append "tree-sitter-" (symbol->string lang)))
                           (grammars c))))))
  (launch (c) (if (daemon? c) "emacsclient -c" "emacs"))
  (command (c) (if (daemon? c) "emacsclient -t" "emacs -nw"))
  (autostart (c d) (and (daemon? c) "sh ~/.config/dots/emacs-session"))
  (retint (c d)
    (and (daemon? c) (themed? c)
         "emacsclient -e \"(load \\\"~/.config/dots/emacs/theme.el\\\" nil t)\" >/dev/null"))
  (gtk-css (c) "#emacs-toolbar { background-color: @theme_bg_color; }")
  (services (c d)
    (cond
     ((daemon? c)
      (list (simple-service 'emacs-daemon home-shepherd-service-type
                            (home-emacs-daemon-shepherd-service (editor-package c)))))
     ((starter? c)
      (list (simple-service 'emacs-starter home-profile-service-type
                            (list emacs-starter))))
     (else '())))
  (config-files (c d)
    (append
     (if (themed? c) (list (list "dots/emacs/theme.el" (emacs-theme-el d))) '())
     (if (daemon? c)
         (list (list "dots/emacs-session"
                     (plain-file "emacs-session"
                     "set -eu
state=${XDG_RUNTIME_DIR:?}/dots-emacs-display
printf '%s\\n' \"${WAYLAND_DISPLAY:?}\" > \"$state.$$\"
mv -f \"$state.$$\" \"$state\"
exec herd restart emacs-daemon
")))
         '()))))

(define vanilla-emacs (make <emacs> #:starter? #f))

(define-method (open-editor (editor <emacs>) terminal)
  (if (daemon? editor) "emacsclient -c -n" (component-launch editor)))
