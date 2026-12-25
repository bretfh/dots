(define-module (dots packages devel ghidra)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system copy)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages java))

(define-public ghidra
  (package
    (name "ghidra")
    (version "12.1.4")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://github.com/NationalSecurityAgency/ghidra/releases/download/"
             "Ghidra_" version "_build/ghidra_" version "_PUBLIC_20260921.zip"))
       (sha256
        (base32 "1nylsa3h7l0vygjrn9ykrwrrr2q9jn9wfp1yhfn5p7fs0gwlkb6x"))))
    (build-system copy-build-system)
    (arguments
     (list
      #:strip-binaries? #f
      #:validate-runpath? #f
      #:install-plan #~'(("." "share/ghidra"))
      #:modules '((guix build copy-build-system)
                  (guix build utils)
                  (guix elf)
                  (ice-9 binary-ports))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install 'patch-elf
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((interp (search-input-file inputs "lib/ld-linux-x86-64.so.2"))
                    (rpath (string-append
                            (dirname (search-input-file inputs "lib/libc.so.6")) ":"
                            (dirname (search-input-file inputs "lib/libstdc++.so.6")))))
                (for-each
                 (lambda (file)
                   (when (elf-file? file)
                     (invoke "patchelf" "--set-interpreter" interp
                             "--set-rpath" rpath file)))
                 (find-files (string-append #$output "/share/ghidra")
                             (lambda (file stat)
                               (string-contains file "/os/linux_x86_64/")))))))
          (add-after 'patch-elf 'write-wrappers
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((root (string-append #$output "/share/ghidra"))
                    (bin (string-append #$output "/bin"))
                    (bash (search-input-file inputs "bin/bash"))
                    (jdk (dirname (dirname (search-input-file inputs "bin/javac")))))
                (mkdir-p bin)
                (for-each
                 (lambda (pair)
                   (let ((wrapper (string-append bin "/" (car pair))))
                     (call-with-output-file wrapper
                       (lambda (port)
                         (format port "#!~a~%export JAVA_HOME=~a~%exec ~a/~a \"$@\"~%"
                                 bash jdk root (cdr pair))))
                     (chmod wrapper #o555)))
                 '(("ghidra" . "ghidraRun")
                   ("ghidra-analyze-headless" . "support/analyzeHeadless")))))))))
    (native-inputs (list patchelf-0.16 unzip))
    (inputs (list bash-minimal glibc `(,gcc "lib") `(,openjdk21 "jdk")))
    (home-page "https://ghidra-sre.org")
    (synopsis "Software reverse engineering suite")
    (description "Ghidra, from the NSA's prebuilt release.")
    (license license:asl2.0)))
