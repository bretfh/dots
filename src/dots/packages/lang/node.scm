(define-module (dots packages lang node)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system copy)
  #:use-module (gnu packages base)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages gcc))

(define-public node-24
  (package
    (name "node")
    (version "24.21.0")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://nodejs.org/dist/v" version
                           "/node-v" version "-linux-x64.tar.xz"))
       (sha256
        (base32 "1mmjdkslkgjgv4klm2sd82zb3ln7327m9ywa55m0yl8ilpamk3px"))))
    (build-system copy-build-system)
    (arguments
     (list
      #:strip-binaries? #f
      #:install-plan
      #~'(("bin" "bin")
          ("include" "include")
          ("lib" "lib")
          ("share" "share"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install 'patch-elf
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((node (string-append #$output "/bin/node")))
                (invoke "patchelf"
                        "--set-interpreter"
                        (search-input-file inputs "lib/ld-linux-x86-64.so.2")
                        "--set-rpath"
                        (string-append
                         (dirname (search-input-file inputs "lib/libc.so.6")) ":"
                         (dirname (search-input-file inputs "lib/libstdc++.so.6")))
                        node)))))))
    (native-inputs (list patchelf-0.16))
    (inputs (list glibc `(,gcc "lib")))
    (home-page "https://nodejs.org")
    (synopsis "Node.js (prebuilt)")
    (description "Node.js from the official prebuilt linux-x64 tarball.")
    (license license:expat)))
