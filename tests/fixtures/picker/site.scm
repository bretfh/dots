(use-modules (dots) (oop goops) (dots desktop theme harbor))

;; The picker must discover an operation defined entirely in this site.
(define-component demo-tool <application>
  (packages (c) '("coreutils"))
  (commands (c d)
    (list (command #:name 'mark-selection
                   #:description "Record a selection in the guest."
                   #:command "touch ~/.picked"))))

(define-component foot <terminal>
  (exec-flag (c) "-e"))

(define server (make <emacs> #:daemon? #t))
(define-desktop desk
  (inherit default-desktop)
  (session niri (with-components sway #:terminal foot #:editor server))
  (bindings (list (key-binding "Mod+G" 'mark-selection)))
  (keyboard (keyboard (layout "us") (options '("ctrl:swapcaps" "numpad:mac"))))
  (themes (list harbor))
  (editor vim)
  (picker fuzzel))

(define guest
  (user #:name "guest" #:desktop desk #:applications (list demo-tool server)
        #:packages '("wtype")))
(site (machine #:host "demo" #:users (list guest)))
