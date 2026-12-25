(use-modules (dots))

;; A headless, loopback-only cache for testing in an isolated VM.
(site #:machines
      (list (machine #:host "cache" #:class <guest>
                     #:applications (list (guix-publish)))))
