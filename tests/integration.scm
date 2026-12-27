;;; A plain site can use these components without unpacking Guix service types.
(use-modules (dots) (oop goops) (srfi srfi-1) (srfi srfi-64))

(test-begin "integration")
(define runner (test-runner-current))
(define-desktop shared
  (inherit default-desktop)
  (session niri sway stumpwm))

(define (providers session)
  (map (lambda (role) (component-name (desktop-provider shared role #:session session)))
       '(bar picker notifier terminal editor lock idler)))

(for-each (lambda (session)
            (test-equal "Wayland providers share desktop preferences"
              '(waybar fuzzel mako alacritty emacs gtklock swayidle)
              (providers session)))
          (list niri sway))
(test-equal "StumpWM adapts the Wayland-specific providers"
  '(stumpwm-mode-line rofi dunst alacritty emacs i3lock xss-lock)
  (providers stumpwm))
(test-assert "each login can select the bundled panel"
  (every (lambda (session)
           (eq? eww (desktop-provider (desktop (inherit shared) (bar eww))
                                       'bar #:session session)))
         (list niri sway stumpwm)))
(test-assert "a session-specific opt-out is respected"
  (not (desktop-provider (desktop (inherit shared)
                                  (session (with-components stumpwm #:picker #f))) 'picker)))
(test-assert "no Eww or Babashka in the standard Wayland toolbar"
  (not (any (lambda (c) (member c '("eww" "babashka")))
            (append-map component-packages (desktop-all default-desktop)))))
(test-assert "notification clients and clipboard tools follow the selected programs"
  (and (member "libnotify" (component-packages mako))
       (member "wl-clipboard" (component-packages sway))
       (member "xclip" (component-packages stumpwm))
       (not (member "wl-clipboard" (component-packages stumpwm)))))
(define (invocation session name)
  (let ((view (desktop-for-session shared session)))
    (command-invocation (find (lambda (cmd) (eq? name (command-name cmd)))
                              (component-commands session view)))))
(test-equal "capture follows the selected display"
  '("niri" "grimshot" "scrot")
  (map (lambda (session) (car (string-split (invocation session 'capture-region) #\space)))
       (list niri sway stumpwm)))

(define personal (user #:name "dev" #:applications
                       (list common-lisp ssh-client network-tools external-display)))
(define other (user #:name "other"))
(define host (machine #:host "demo" #:users (list personal other)))
(test-equal "groups from selected utilities" '("netdev" "i2c") (user-groups personal host))
(test-equal "no privilege leaks to another account" '() (user-groups other host))
(test-equal "background scanning is opt-in" '() (component-system-services network-tools host))
(test-equal "enable the scan policy explicitly" 1
  (length (component-system-services (make <network-tools> #:background-scan? #t) host)))
(test-equal "Lisp runs without a desktop" '("sbcl" "sbcl-slynk") (component-packages common-lisp))
(test-assert "site libraries are local to that component instance"
  (and (member "sbcl-trial" (component-packages (make <common-lisp> #:libraries '("sbcl-trial"))))
       (not (member "sbcl-trial" (component-packages common-lisp)))))
(define dev (user #:name "coder" #:desktop niri #:package-groups (list build-tools)))
(define bare (user #:name "bare" #:desktop (desktop (inherit shared) (package-groups '()))))
(test-equal "desktop defaults and explicitly requested tools compose"
  '(daily-tools desktop-tools desktop-fonts build-tools)
  (map car (user-package-groups dev host)))
(test-equal "clear the desktop defaults" '() (user-package-groups bare host))
(test-equal "no desktop groups on a server login" '() (user-package-groups other host))
(test-assert "audio and color tools ship together"
  (every (lambda (name) (member name (cdr desktop-tools))) '("pavucontrol" "gammastep")))
(test-assert "Emacs pairs Lisp editors with their runtimes"
  (every (lambda (name) (member name (component-packages emacs)))
         '("emacs-sly" "sbcl" "emacs-geiser-guile" "guile" "emacs-cider" "clojure-tools")))
(test-equal "vanilla editor is unbundled" 1 (length (component-packages vanilla-emacs)))
(define server (machine #:class <guest> #:host "server" #:package-groups (list daily-tools)))
(test-equal "same group at System scope" (list daily-tools) (machine-package-groups server))
(test-assert "System realizes selected group" (pair? (machine-packages server)))
(test-error "System groups need a System" #t
  (machine #:host "files" #:package-groups (list daily-tools)))
(test-end "integration")
(exit (zero? (test-runner-fail-count runner)))
