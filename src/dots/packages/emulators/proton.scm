(define-module (dots packages emulators proton)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system copy)
  #:use-module (guix build-system trivial)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages sdl)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages vulkan)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xorg)
  #:use-module (dots build channels)
  #:export (proton-container))

(define-public ge-proton
  (and (nonguix-available?)
       (package
         (name "ge-proton")
         (version "11-12")
         (source
          (origin
            (method url-fetch)
            (uri (string-append
                  "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/"
                  "GE-Proton" version "/GE-Proton" version "-x86_64.tar.gz"))
            (sha256
             (base32 "0w2xmzbjk457drsyy8xa0z37qqass4z0vbn3gkxvngbw86g1b585"))))
         (build-system copy-build-system)
         (arguments
          (list #:install-plan #~'(("." "share/ge-proton"))
                #:validate-runpath? #f
                #:strip-binaries? #f
                #:patch-shebangs? #f))
         (supported-systems '("x86_64-linux"))
         (home-page "https://github.com/GloriousEggroll/proton-ge-custom")
         (synopsis "Proton with extra game fixes")
         (description "GloriousEggroll's Proton build.")
         (license ((@ (nonguix licenses) nonfree) "https://github.com/GloriousEggroll/proton-ge-custom")))))

(define-public proton-libs
  `(("vulkan-loader" ,vulkan-loader)
    ("libx11" ,libx11)
    ("libxext" ,libxext)
    ("libxcursor" ,libxcursor)
    ("libxi" ,libxi)
    ("libxrandr" ,libxrandr)
    ("libxrender" ,libxrender)
    ("libxcomposite" ,libxcomposite)
    ("libxfixes" ,libxfixes)
    ("libxinerama" ,libxinerama)
    ("libxxf86vm" ,libxxf86vm)
    ("libxkbcommon" ,libxkbcommon)
    ("gnutls" ,gnutls)
    ("sdl2" ,sdl2)
    ("dbus" ,dbus)))

;; nonguix-container is syntax, so only expand it when its module exists.
;; Keep the form constant. Package inputs are ordinary arguments.
(define (proton-container name launcher description)
  (let ((make-container
         (eval '(lambda (base title program libraries summary)
                  (nonguix-container->package
                   (nonguix-container
                    (inherit base)
                    (name title)
                    (packages (append libraries (ngc-packages base)))
                    (wrap-package program)
                    (run (string-append "/bin/" title))
                    (link-files '("share"))
                    (description summary))))
               (resolve-module '(nonguix multiarch-container)))))
    (make-container ((@ (nongnu packages game-client) steam-container-for) mesa)
                    name launcher proton-libs description)))
