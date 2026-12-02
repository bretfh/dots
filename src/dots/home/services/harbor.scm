(define-module (dots home services harbor)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 format)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix build-system trivial)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module ((harbor packages river) #:select (river))
  #:use-module ((harbor packages harbor) #:select ((harbor . harbor-package)))
  #:use-module ((harbor packages fonts) #:select (font-nunito))
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:use-module (dots input)
  #:use-module (dots theme base)
  #:use-module (dots config ini)
  #:use-module ((dots home services mako) #:select (<mako>))
  #:export (<harbor> harbor <harbor-bar> harbor-bar home-harbor-service-type))

(define home-harbor-service-type
  (service-type
   (name 'home-harbor)
   (extensions
    (list (service-extension home-profile-service-type
                             (lambda (config) (list (list harbor-package "bin"))))))
   (default-value #f)
   (description "Harbor, in the home profile.")))

(define-class <harbor-bar> (<bar>))
(define harbor-bar (make <harbor-bar> #:name 'harbor-bar))

(define-method (component-packages (c <harbor-bar>)) '())
(define-method (component-launch (c <harbor-bar>)) "harbor")

(define-method (component-services (c <harbor-bar>) desktop)
  (list (service home-harbor-service-type)))

(define-method (component-config-files (c <harbor-bar>) desktop)
  `(("harbor/init.lisp" ,(desktop-asset desktop "harbor/init.lisp"))))

(define-method (component-layers (c <harbor-bar>))
  '(("harbor" (layer . "top") (radius . 12) (blur? . #t))))

(define-class <harbor> (<compositor>))
(define harbor (make <harbor> #:name 'harbor))

(define-method (component-launch (c <harbor>)) "harbor-session")
(define-method (component-xdg-name (c <harbor>)) "Harbor")
(define-method (component-pam (c <harbor>)) '("harbor"))

(define (harbor-gsettings desktop)
  (list "gsettings set org.gnome.desktop.wm.preferences button-layout 'close,minimize,maximize:'"
        (format #f "gsettings set org.gnome.desktop.interface color-scheme '~a'"
                (if (theme-dark? (desktop-theme desktop)) "prefer-dark" "prefer-light"))))

(define (harbor-autostarts desktop)
  (let ((drawn (list (desktop-bar desktop) (desktop-wallpaper desktop)
                     (desktop-idler desktop))))
    (append (list (format #f "dbus-update-activation-environment --systemd \
WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=~a"
                          (component-xdg-name harbor)))
            (harbor-gsettings desktop)
            (filter-map (lambda (c)
                          (cond ((memq c drawn) #f)
                                ((is-a? c <mako>)
                                 "mako -c \"${XDG_CONFIG_HOME:-$HOME/.config}/harbor/mako\"")
                                (else (component-autostart c desktop))))
                        (desktop-primaries desktop)))))

(define (harbor-mako desktop)
  (let ((theme (desktop-theme desktop)))
    (ini
     `((#f (font . "Nunito 11")
           (background-color . ,(theme-color-or theme 'bg "#f3f1ec"))
           (text-color . ,(theme-color-or theme 'fg "#353535"))
           (border-color . "#b7b1a8")
           (border-size . 1)
           (border-radius . 7)
           (padding . 12)
           (margin . "34,12,0,12")
           (width . 360)
           (default-timeout . 6000)
           (anchor . top-right))
       ("urgency=high" (default-timeout . 0) (border-color . "#a65339"))
       ("mode=do-not-disturb" (invisible . 1))))))

(define (harbor-environment desktop)
  (let ((keyboard (desktop-keyboard desktop)))
    (format #f "export XKB_DEFAULT_LAYOUT=~a\nexport XKB_DEFAULT_OPTIONS=~a\n"
            (keyboard-layout keyboard)
            (keyboard-options-string keyboard))))

(define (harbor-init desktop)
  (let ((terminal (and=> (desktop-terminal desktop) component-launch)))
    (string-append
     "(in-package #:harbor/user)\n\n"
     "(load-desk)\n"
     "(start-slynk)\n"
     (if terminal (format #f "(setq-default 'terminal ~s)\n" terminal) ""))))

(define %harbor-portals "\
[preferred]
default=gnome;gtk;
org.freedesktop.impl.portal.Access=gtk;
org.freedesktop.impl.portal.Notification=gtk;
org.freedesktop.impl.portal.Secret=gnome-keyring;
")

(define-method (component-config-files (c <harbor>) desktop)
  `(("harbor/autostart"
     ,(plain-file "harbor-autostart"
                  (string-concatenate
                   (map (lambda (line) (string-append line " &\n"))
                        (harbor-autostarts desktop)))))
    ("harbor/session.lisp"
     ,(plain-file "harbor-session.lisp" (harbor-init desktop)))
    ("harbor/environment"
     ,(plain-file "harbor-environment" (harbor-environment desktop)))
    ("harbor/mako"
     ,(plain-file "harbor-mako" (harbor-mako desktop)))
    ("xdg-desktop-portal/harbor-portals.conf"
     ,(plain-file "harbor-portals.conf" %harbor-portals))))

(define %init "\
#!/bin/sh
export XDG_CURRENT_DESKTOP=~a
export PATH=\"$HOME/.guix-home/profile/bin:$HOME/.guix-profile/bin:$PATH\"
export XDG_DATA_DIRS=\"$HOME/.guix-home/profile/share:$HOME/.guix-profile/share:${XDG_DATA_DIRS:-/run/current-system/profile/share}\"
log=\"${XDG_STATE_HOME:-$HOME/.local/state}/harbor.log\"
mkdir -p \"$(dirname \"$log\")\"
[ -f \"$log\" ] && mv -f \"$log\" \"$log.1\"
export HARBOR_CONFIG=\"${XDG_CONFIG_HOME:-$HOME/.config}/harbor/session.lisp\"
autostart=\"${XDG_CONFIG_HOME:-$HOME/.config}/harbor/autostart\"
[ -f \"$autostart\" ] && sh \"$autostart\" >>\"$log\" 2>&1
export HARBOR_FOLLOWS=\"$HOME/.guix-home/profile/bin/harbor\"
failures=0
good=
fallback=
while :; do
  began=$(date +%s)
  harbor=${fallback:-$(readlink -f \"$HARBOR_FOLLOWS\")}
  [ -x \"$harbor\" ] || harbor=~a
  \"$harbor\" >>\"$log\" 2>&1
  status=$?
  [ \"$status\" -eq 0 ] && break
  if [ -n \"$HARBOR_RIVER\" ] && ! kill -0 \"$HARBOR_RIVER\" 2>/dev/null; then
    echo \"$(date +%T) river is gone\" >>\"$log\"
    exit 0
  fi
  fallback=
  if [ \"$status\" -eq 3 ]; then
    good=$harbor
    echo \"$(date +%T) home changed; starting the new harbor\" >>\"$log\"
    continue
  fi
  if [ $(( $(date +%s) - began )) -ge 60 ]; then
    good=$harbor
  elif [ -n \"$good\" ] && [ \"$good\" != \"$harbor\" ]; then
    echo \"$(date +%T) the new harbor failed to start; going back to $good\" >>\"$log\"
    fallback=$good
    continue
  fi
  if [ $(( $(date +%s) - began )) -lt 60 ]; then failures=$((failures + 1)); else failures=1; fi
  [ \"$failures\" -ge 3 ] && break
  echo \"$(date +%T) harbor ended; starting it again\" >>\"$log\"
done
echo \"$(date +%T) leaving the session\" >>\"$log\"
[ -n \"$HARBOR_RIVER\" ] && kill \"$HARBOR_RIVER\"
")

(define harbor-session
    (package
      (name "harbor-session")
      (version "0.0.1")
      (source #f)
      (build-system trivial-build-system)
      (arguments
       (list
        #:modules '((guix build utils))
        #:builder
        #~(begin
            (use-modules (guix build utils))
            (let* ((bin (string-append #$output "/bin"))
                   (init (string-append bin "/harbor-session-init"))
                   (start (string-append bin "/harbor-session")))
              (mkdir-p bin)
              (call-with-output-file init
                (lambda (port)
                  (format port #$%init #$(component-xdg-name harbor)
                          (string-append #$harbor-package:bin "/bin/harbor"))))
              (chmod init #o555)
              (call-with-output-file start
                (lambda (port)
                  (format port "#!/bin/sh~%~
environment=\"${XDG_CONFIG_HOME:-$HOME/.config}/harbor/environment\"~%~
[ -f \"$environment\" ] && . \"$environment\"~%~
export HARBOR_RIVER=$$~%~
exec ~a -c ~a~%"
                          #$(file-append river "/bin/river") init)))
              (chmod start #o555)))))
      (home-page "https://github.com/bretfh/harbor")
      (synopsis "Harbor wayland session")
      (description "Starts river with Harbor managing the windows and drawing
the desktop.")
      (license license:gpl3+)))

(define-method (component-packages (c <harbor>))
  (list harbor-session font-nunito "glib:bin" "gsettings-desktop-schemas"))

(define harbor-login
  (package
    (name "harbor-login")
    (version "0.0.1")
    (source #f)
    (build-system trivial-build-system)
    (arguments
     (list
      #:modules '((guix build utils))
      #:builder
      #~(begin
          (use-modules (guix build utils))
          (let* ((bin (string-append #$output "/bin"))
                 (sessions (string-append #$output "/share/wayland-sessions"))
                 (login (string-append bin "/harbor-login")))
            (mkdir-p bin)
            (mkdir-p sessions)
            (call-with-output-file login
              (lambda (port)
                (format port "#!/bin/sh~%~
exec \"$HOME/.guix-home/profile/bin/harbor-session\" \"$@\"~%")))
            (chmod login #o555)
            (call-with-output-file (string-append sessions "/harbor.desktop")
              (lambda (port)
                (format port "[Desktop Entry]~%~
Name=Harbor~%~
Comment=river, with Harbor managing the windows and drawing the desktop~%~
Exec=~a~%~
Type=Application~%~
DesktopNames=Harbor~%"
                        login)))))))
    (home-page "https://github.com/bretfh/harbor")
    (synopsis "Harbor login entry")
    (description "The wayland-sessions entry for Harbor.  It starts whatever
harbor-session the user's home profile holds, so the login screen never has to
change when Harbor does.")
    (license license:gpl3+)))

(define-method (component-session (c <harbor>) desktop) harbor-login)

(define %harbor-gtk-css "\
headerbar, .titlebar:not(headerbar) {
  background-image: linear-gradient(#dedede, #c4c4c4);
  border-bottom: 1px solid #ababab;
  box-shadow: none;
  min-height: 26px;
  padding: 0 7px;
}
headerbar:backdrop, .titlebar:not(headerbar):backdrop {
  background-image: linear-gradient(#ededed, #dedede);
}
headerbar .title, windowtitle .title {
  font-family: Nunito;
  font-weight: bold;
  font-size: 12px;
  color: #353535;
}
headerbar:backdrop .title, windowtitle:backdrop .title { color: #606060; }

button.titlebutton.close, button.titlebutton.minimize, button.titlebutton.maximize {
  min-width: 11px;
  min-height: 11px;
  margin: 0 5px;
  padding: 0;
  border: none;
  border-radius: 50%;
  box-shadow: none;
  background-image: none;
}
button.titlebutton.close { background-color: #b98c66; }
button.titlebutton.minimize { background-color: #b9b9b9; }
button.titlebutton.maximize { background-color: #8ba8c8; }
button.titlebutton image {
  color: transparent;
  -gtk-icon-size: 8px;
}
headerbar:hover button.titlebutton image { color: #4b3a2b; }
headerbar:backdrop button.titlebutton { background-color: #c1beb9; }
headerbar:backdrop button.titlebutton image { color: transparent; }

windowcontrols button {
  min-width: 0;
  min-height: 0;
  margin: 0 2px;
  padding: 0;
  border: none;
  box-shadow: none;
  background: none;
}
windowcontrols button image {
  min-width: 8px;
  min-height: 8px;
  padding: 2px;
  margin: 0;
  border-radius: 50%;
  -gtk-icon-size: 8px;
  color: transparent;
}
windowcontrols button.close image { background-color: #b98c66; }
windowcontrols button.minimize image { background-color: #b9b9b9; }
windowcontrols button.maximize image { background-color: #8ba8c8; }
windowcontrols:hover button image { color: #4b3a2b; }
windowcontrols button.close:active image { background-color: #94694a; }
windowcontrols button.minimize:active image { background-color: #949494; }
windowcontrols button.maximize:active image { background-color: #6585a8; }
windowcontrols:backdrop button image { background-color: #c1beb9; }
windowcontrols:backdrop:hover button.close image { background-color: #b98c66; }
windowcontrols:backdrop:hover button.minimize image { background-color: #b9b9b9; }
windowcontrols:backdrop:hover button.maximize image { background-color: #8ba8c8; }

button.text-button:not(.flat), button.suggested-action, button.destructive-action,
.dialog-action-area button, dialog button {
  min-height: 24px;
  padding: 1px 13px;
  border-radius: 13px;
  border: 1px solid #797168;
  background-image: linear-gradient(#f7f5f0, #e5e1dc);
  box-shadow: 0 1px rgba(23, 23, 23, 0.17);
  color: #353535;
  font-family: Nunito SemiBold;
  font-size: 12px;
}
button.text-button:not(.flat):hover, .dialog-action-area button:hover, dialog button:hover {
  border-color: #615a53;
  background-image: linear-gradient(#f7f5f0, #f0ece7);
}
button.text-button:not(.flat):active, .dialog-action-area button:active, dialog button:active {
  background-image: linear-gradient(#c8c1b9, #ded8d1);
  box-shadow: inset 0 1px rgba(23, 23, 23, 0.2);
}
button.suggested-action {
  background-image: linear-gradient(@harbor_accent_top, @harbor_accent_bottom);
  border-color: @harbor_accent_edge;
  color: #fffaf4;
  font-weight: bold;
}
button.destructive-action {
  background-image: linear-gradient(#944e3b, #793e30);
  border-color: #793e30;
  color: #fffaf4;
  font-weight: bold;
}

*:selected, row:selected, treeview.view:selected, selection {
  background-color: @harbor_selection;
  color: @harbor_selection_ink;
}
*:focus-visible, *:focus { outline-color: @harbor_focus; }
.sidebar, .navigation-sidebar, placessidebar { background-color: #e0dcd5; }
")

(define-method (component-gtk-css (c <harbor>)) %harbor-gtk-css)

(define-method (component-gtk-import (c <harbor>)) "harbor-accent.css")

(define-method (component-gtk-settings (c <harbor>))
  '((gtk-decoration-layout . "close,minimize,maximize:")))
