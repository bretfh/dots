(define-module (dots packages chatgpt)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (gnu packages hardware)
  #:use-module (gnu packages libusb)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages virtualization)
  #:use-module (nonguix build-system chromium-binary)
  #:use-module ((nonguix licenses) #:prefix license:))

(define-public chatgpt
  (package
    (name "chatgpt")
    (version "26.1007.71326")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://persistent.oaistatic.com/codex-app-prod/linux/deb/"
             "pool/main/c/chatgpt/chatgpt_" version "_amd64.deb"))
       (sha256
        (base32 "0mpmf5s3dffm8qcvbcpxrpnkqlqbdqn9f16dsj85lbvi654nn00f"))))
    (supported-systems '("x86_64-linux"))
    (build-system chromium-binary-build-system)
    (arguments
     (list
      #:modules '((nonguix build chromium-binary-build-system)
                  (guix build utils)
                  (nonguix build utils)
                  (ice-9 textual-ports)
                  (ice-9 binary-ports)
                  (rnrs bytevectors))
      #:validate-runpath? #f
      #:strip-binaries? #f
      #:wrapper-plan
      #~'(("lib/chatgpt/ChatGPT" (("out" "/lib/chatgpt")))
          "lib/chatgpt/browser_crashpad_handler"
          "lib/chatgpt/resources/cua_node/bin/node"
          "lib/chatgpt/resources/cua_node/lib/node_modules/@oai/sky/bin/linux/sky_linux_x64"
          "lib/chatgpt/resources/cua_node/lib/node_modules/@oai/cua/bin/linux/sky_linux_x64"
          "lib/chatgpt/resources/plugins/openai-bundled/plugins/chrome/extension-host/linux/x64/extension-host")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'binary-unpack 'setup-cwd
            (lambda _
              (copy-recursively "usr/" ".")
              (for-each delete-file-recursively
                        '("usr" "etc" "share/lintian" "share/swcatalog"))
              (substitute* "share/applications/chatgpt.desktop"
                (("^Exec=chatgpt")
                 (string-append "Exec=" #$output "/bin/chatgpt"))
                (("x-scheme-handler/http;x-scheme-handler/https;") ""))))
          (add-after 'setup-cwd 'skip-process-report
            (lambda _
              (let* ((asar "lib/chatgpt/resources/app.asar")
                     (old "if (isLinux() && process.report) {")
                     (new "if (false     && process.report) {")
                     (at (string-contains
                          (call-with-input-file asar get-string-all
                            #:encoding "ISO-8859-1")
                          old)))
                (unless at
                  (error "detect-libc report check not found"))
                (call-with-port (open-file asar "r+b")
                  (lambda (port)
                    (seek port at SEEK_SET)
                    (put-bytevector port (string->utf8 new)))))))
          (add-after 'install 'symlink-binary-file
            (lambda _
              (mkdir-p (string-append #$output "/bin"))
              (delete-file (string-append #$output "/bin/chatgpt"))
              (symlink (string-append #$output "/lib/chatgpt/ChatGPT")
                       (string-append #$output "/bin/chatgpt"))
              (symlink (string-append #$output "/lib/chatgpt/resources/codex")
                       (string-append #$output "/bin/codex")))))))
    (inputs (list bubblewrap libusb openssl tpm2-tss))
    (home-page "https://developers.openai.com/codex/app")
    (synopsis "ChatGPT desktop app")
    (description "OpenAI's ChatGPT desktop app with Codex, from the Linux preview .deb.")
    (license (license:nonfree "https://openai.com/policies/terms-of-use"))))
