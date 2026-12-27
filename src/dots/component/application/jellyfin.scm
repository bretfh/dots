;;; Machine-scoped Jellyfin. Preserve media and state outside the image.
(define-module (dots component application jellyfin)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (gnu services)
  #:use-module (gnu services containers)
  #:use-module (gnu services docker)
  #:use-module (gnu services dbus)
  #:use-module (gnu services desktop)
  #:use-module (dots component)
  #:use-module (dots command)
  #:export (jellyfin))

;; Jellyfin 12.4.0, pinned multi-platform index. Sites can select another image.
(define %jellyfin-image
  "jellyfin/jellyfin@sha256:fea863d0cd9ec445985d9c75fc6ed64e38a1d2766cf0c250a33d553f4fc1b771")

(define-component media-server <system-application> #:name 'jellyfin
  #:slots ((library #:init-keyword #:library #:getter library-path)
           (state #:init-keyword #:state #:getter state-path)
           (image #:init-keyword #:image #:getter server-image)
           (requires #:init-keyword #:requires #:getter prerequisites)
           (listen #:init-keyword #:listen #:getter listen-address)
           (port #:init-keyword #:port #:getter listen-port))
  (description (c)
    (format #f "Jellyfin at ~a:~a. Read-only library ~a. Configuration and cache under ~a. Image ~a."
            (listen-address c) (listen-port c) (library-path c) (state-path c) (server-image c)))
  (packages (c) '("curl"))
  (commands (c machine)
    (list (http-check #:name 'check-jellyfin #:description "Check the local Jellyfin HTTP health endpoint."
                      #:listener (component-listener c) #:path "/health")))
  (listener (c) (list (listen-address c) (listen-port c)))
  (system-dependencies (c)
    (list dbus-root-service-type elogind-service-type polkit-service-type
          containerd-service-type docker-service-type oci-service-type))
  (system-services (c m)
    (let* ((state (state-path c))
           (binding (string-append (listen-address c) ":" (number->string (listen-port c))))
           (container
            (oci-container-configuration
             (image (server-image c))
             (provision "jellyfin")
             (requirement (cons 'firewall (prerequisites c)))
             (auto-start? #t)
             (respawn? #t)
             (ports (list (cons binding "8096")))
             ;; --mount requires the source to exist. A volume shorthand
             ;; would silently create an empty library at a misspelled path.
             (extra-arguments
              (list "--mount" (string-append "type=bind,source=" (library-path c)
                                             ",target=/media,readonly")))
             (volumes (list (cons (string-append state "/config") "/config")
                            (cons (string-append state "/cache") "/cache"))))))
      (list (simple-service 'jellyfin oci-service-type
                            (oci-extension (containers (list container))))))))

(define* (jellyfin #:key library (image %jellyfin-image) (access '())
                   (listen (if (null? access) "127.0.0.1" "0.0.0.0")) (port 8096)
                   (state "/srv/jellyfin") (requires '()))
  "Serve LIBRARY read-only. Override IMAGE or supply required mount services as needed."
  (unless (and (string? image) (not (string-null? image))
               (not (string-prefix? "-" image)) (not (string-any char-whitespace? image))
               (every (lambda (p) (and (string? p) (absolute-file-name? p)
                                       (not (string-index p #\:))
                                       (not (any (lambda (part) (member part '("" "." "..")))
                                                 (cdr (string-split p #\/))))))
                      (list library state))
               (not (string-any (char-set #\, #\" #\newline #\return) library))
               (not (or (equal? library state)
                        (string-prefix? (string-append library "/") state)
                        (string-prefix? (string-append state "/") library)))
               (list? requires) (every symbol? requires))
    (error "expected an image, separate absolute library/state paths and Shepherd prerequisites"))
  (make <media-server> #:library library #:image image #:access access #:listen listen
        #:port port #:state state #:requires requires))
