;;; Attach an inspection snapshot to the same Home that was evaluated.
(define-module (dots build home)
  #:use-module (dots build resolution)
  #:use-module (dots site)
  #:use-module (dots site machine)
  #:use-module (dots site user)
  #:use-module (dots desktop)
  #:use-module (dots tools inspect)
  #:use-module (gnu home)
  #:use-module ((dots component import) #:select (user-file-plans))
  #:use-module (srfi srfi-1)
  #:export (select-home))

;; Only used by the explicit update entry points. Builds and VM evaluation
;; must never consult the invoking user's current Home.
(define (check-existing-inputs u m)
  (let ((files (append-map third (resolve user-file-plans u m)))
        (home (getenv "HOME")))
    (define* (check relative #:optional (kind "Emacs"))
      (let* ((live (string-append home "/" relative))
             (managed (string-append home "/.guix-home/files/" relative))
             (info (false-if-exception (lstat live))))
        (when (and info
                   (not (and (eq? 'symlink (stat:type info))
                             (file-exists? managed) (file-exists? live)
                             (equal? (canonicalize-path managed) (canonicalize-path live)))))
          (error (string-append "existing " kind " configuration outside Guix Home, migrate it or omit its import") live))))
    (let ((components (resolve user-components u m)))
      (when (and components (assoc ".codex/config.toml" (desktop-home-files components)))
        (check ".codex/config.toml" "Codex")))
    (when (any (lambda (file) (assoc file files)) '("emacs/init.el" "emacs/early-init.el"))
      (for-each check '(".emacs" ".emacs.el" ".emacs.d/init.el" ".emacs.d/early-init.el"
                        ".config/emacs/init.el" ".config/emacs/early-init.el")))))

(define* (select-home s #:key (host (getenv "DOTS_HOSTNAME"))
                      (user (getenv "DOTS_USER"))
                      (check-existing? #f) #:rest args)
  "Return the Home and its matching inspection snapshot for USER on HOST."
  (with-resolution
    (check-keywords args)
    (let* ((m (select-machine s #:host host))
           (u (select-user s #:host host #:user user))
           (home (resolve machine-home m u)))
      (when check-existing? (check-existing-inputs u m))
      (home-environment
       (inherit home)
       (services (cons (explanation-service u m #:command "dots-home")
                       (home-environment-user-services home)))))))
