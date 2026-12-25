;;; A Guix substitute server. Trust and the signing key belong to the site.
(define-module (dots component application guix-publish)
  #:use-module (oop goops)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (dots component)
  #:use-module (dots component intent)
  #:export (guix-publish))

(define-component publisher <system-application> #:name 'guix-publish
  #:slots ((listen #:init-keyword #:listen #:getter listen-address)
           (port #:init-keyword #:port #:getter listen-port)
           (cache #:init-keyword #:cache #:getter cache-directory))
  (description (c)
    (format #f "Serve Guix substitutes at ~a:~a. Cache in ~a. Clients must authorize the signing key."
            (listen-address c) (listen-port c) (cache-directory c)))
  (packages (c) '("curl"))
  (intents (c machine)
    (list (http-check #:name 'check-guix-publish #:description "Read the local Guix cache information."
                      #:listener (component-listener c) #:path "/nix-cache-info")))
  (listener (c) (list (listen-address c) (listen-port c)))
  (system-services (c m)
    (list (service guix-publish-service-type
                   (guix-publish-configuration
                    (host (listen-address c))
                    (port (listen-port c))
                    (cache (cache-directory c))
                    (compression '(("zstd" 3))))))))

(define* (guix-publish #:key (access '())
                       (listen (if (null? access) "127.0.0.1" "0.0.0.0")) (port 8080)
                       (cache "/var/cache/publish"))
  "Publish substitutes locally unless the site chooses a network listener."
  (unless (absolute-file-name? cache) (error "expected absolute cache directory" cache))
  (make <publisher> #:access access #:listen listen #:port port #:cache cache))
