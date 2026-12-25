(define-module (dots packages lang miser)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages libffi)
  #:use-module (gnu packages lisp)
  #:use-module (gnu packages pkg-config)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils))

(define-public miser
  (package
    (name "miser")
    (version "0.1.0")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/coalton-lang/miser"
                           "/tar.gz/refs/tags/v" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "016dba1p1p95kn7yg36nmcknid6ifc41d8v46caqim984qsygb0l"))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:make-flags #~(list (string-append "CC=" #$(cc-for-target))
                           (string-append "MISER_VERSION=" #$version))
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (add-after 'unpack 'locate-shell
            (lambda _
              (let ((sh (string-append #$(this-package-input "bash-minimal")
                                       "/bin/sh")))
                (substitute* "src/vm/os_posix.c"
                  (("/bin/sh") sh))
                ;; The process test writes a script with a fixed byte count.
                (substitute* "tests/vm/test_os.c"
                  (("/bin/sh") sh)
                  (("FIX\\(17\\)")
                   (format #f "FIX(~a)" (+ 10 (string-length sh))))))))
          (replace 'build
            (lambda* (#:key make-flags #:allow-other-keys)
              (apply invoke "make" "release" make-flags)
              (apply invoke "make" "subset" "SUBSET=microcl" make-flags)
              (invoke "build/miser" "tools/build-executable.lisp"
                      "build/miser-microcl" "build/subsets/microcl.mir"
                      "build/miser-vm")))
          (replace 'check
            (lambda* (#:key tests? make-flags #:allow-other-keys)
              (when tests?
                (apply invoke "make" "test" "test-xc" "test-lisp"
                       "test-stripping" make-flags))))
          (replace 'install
            (lambda _
              ;; REQUIRE resolves modules beside the real executable.
              ;; MicroCL tapes are incompatible with the complete world.
              (let ((bin (string-append #$output "/bin"))
                    (lib (string-append #$output "/libexec/miser")))
                (define (install-runtime name dir modules)
                  (install-file (string-append "build/" name) dir)
                  (copy-recursively modules (string-append dir "/modules"))
                  (symlink (string-append dir "/" name)
                           (string-append bin "/" name)))
                (mkdir-p bin)
                (install-runtime "miser" lib "build/modules")
                (install-runtime "miser-microcl" (string-append lib "/microcl")
                                 "build/subsets/microcl/modules")
                (install-file "build/miser-vm" lib)
                (symlink (string-append lib "/miser-vm")
                         (string-append bin "/miser-vm"))
                (install-file "docs/manual.md"
                              (string-append #$output "/share/doc/miser")))))
          (add-after 'strip 'check-installed-runtimes
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke (string-append #$output "/bin/miser")
                        "-e" "(require :miser-ffi)")
                (invoke (string-append #$output "/bin/miser-microcl")
                        "-e" "(require :miser-thread)")))))))
    (native-inputs (list pkg-config sbcl))
    (inputs (list bash-minimal libffi))
    (supported-systems '("x86_64-linux" "aarch64-linux"))
    (home-page "https://github.com/coalton-lang/miser")
    (synopsis "Compact Common Lisp implementation with a bytecode virtual machine")
    (description
     "Miser compiles Common Lisp to portable bytecode and can save a running
Lisp world or deliver standalone executables.  This package provides the full
@command{miser} implementation, the smaller @command{miser-microcl} development
environment and @command{miser-vm} for running saved worlds.")
    (license license:expat)))
