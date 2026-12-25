(define-module (dots packages www freefall)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system copy)
  #:use-module (guix build-system emacs)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages image)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages pulseaudio)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xiph)
  #:use-module (gnu packages xorg))

(define-public freefall-skydive
  (package
    (name "freefall-skydive")
    (version "0.12.8")
    (supported-systems '("x86_64-linux"))
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://github.com/colonelpanic8/freefall/releases/download/v"
             version "/freefall-v" version "-linux-x86_64.tar.gz"))
       (sha256
        (base32 "0q7lqsvbxi9bd85izys32lcsa71i66wrjvhahk3kqgwm441716xm"))))
    (build-system copy-build-system)
    (arguments
     (list
      #:strip-binaries? #f
      #:install-plan
      #~'(("freefall" "bin/freefall")
          ("freefall-rtc" "bin/freefall-rtc")
          ("freefall-wayland" "bin/freefall-wayland")
          ("freefall.desktop" "share/applications/")
          ("freefall.svg" "share/icons/hicolor/scalable/apps/")
          ("freefall.png" "share/icons/hicolor/256x256/apps/")
          ("io.github.colonelpanic8.freefall.appdata.xml" "share/metainfo/")
          ("README.md" "share/doc/freefall/")
          ("LICENSE" "share/doc/freefall/"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install 'patch-executables
            (lambda* (#:key inputs #:allow-other-keys)
              ;; Keep the workers next to the main executable for current_exe().
              (let ((loader (search-input-file inputs "lib/ld-linux-x86-64.so.2"))
                    (rpath (string-join
                            (map (lambda (lib)
                                   (dirname (search-input-file inputs lib)))
                                 '("lib/libc.so.6" "lib/libgcc_s.so.1"
                                   "lib/libgbm.so.1" "lib/libpipewire-0.3.so.0"
                                   "lib/libopus.so.0" "lib/libxcb.so.1"
                                   "lib/libxkbcommon.so.0" "lib/libwayland-client.so.0"
                                   "lib/libEGL.so.1" "lib/libX11.so.6"))
                            ":")))
                (for-each
                 (lambda (bin)
                   (invoke "patchelf" "--set-interpreter" loader
                           "--set-rpath" rpath bin))
                 (find-files (string-append #$output "/bin") "^freefall"))
                (wrap-program (string-append #$output "/bin/freefall")
                  '("PATH" prefix
                    (#$(file-append pulseaudio "/bin")
                     #$(file-append grim "/bin")
                     #$(file-append wtype "/bin")))))))
          (add-after 'patch-executables 'check-client
            (lambda _
              (invoke (string-append #$output "/bin/freefall") "--help"))))))
    (native-inputs (list patchelf-0.16))
    (inputs (list bash-minimal glibc `(,gcc "lib") mesa libglvnd pipewire
                  opus libxcb libxkbcommon libx11 wayland))
    (home-page "https://github.com/colonelpanic8/freefall")
    (synopsis "Unofficial Skydive client for Linux (upstream binaries)")
    (description
     "Freefall streams screen frames and optional microphone audio to Skydive
over WebRTC and handles desktop input and annotations.  This package installs
the upstream Linux release, including its RTC and Wayland workers.")
    (license license:expat)))

(define-public emacs-freefall
  (package
    (name "emacs-freefall")
    (version "0.1.0")
    (source (local-file "freefall.el"))
    (build-system emacs-build-system)
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'pin-client
                 (lambda _
                   (substitute* "freefall.el"
                     (("freefall-program \"freefall\"")
                      (string-append "freefall-program \""
                                     #$(file-append freefall-skydive "/bin/freefall")
                                     "\""))))))))
    (home-page (package-home-page freefall-skydive))
    (synopsis "Control Freefall desktop sessions from Emacs")
    (description
     "Provides an offline demo, live text and voice sessions, editable region
prompts, and explicit confirmation controls for the Freefall client.")
    (license license:gpl3+)))
