(define-module (dots games wow)
  #:use-module (srfi srfi-1)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module (guix packages)
  #:use-module (dots shell)
  #:use-module (dots packages wow-addons)
  #:export (wow-install wow-install? wow-install-root wow-install-flavor
            battlenet-wow-root wow-addons-directory wow-addon-services))

(define-record-type* <wow-install> wow-install make-wow-install
  wow-install?
  (root   wow-install-root)
  (flavor wow-install-flavor (default "_forever_")))

(define (battlenet-wow-root home)
  (string-append home "/.local/share/guix-sandbox-home/Games/battlenet/pfx/drive_c/"
                 "Program Files (x86)/World of Warcraft"))

(define (wow-addons-directory w)
  (string-append (wow-install-root w) "/" (wow-install-flavor w) "/Interface/AddOns"))

(define (declared addons)
  (append-map (lambda (p)
                (map (lambda (f) #~(cons #$f #$(file-append p "/share/wow/addons/" f)))
                     (wow-addon-folders p)))
              addons))

(define (sync-addons w addons)
  (with-imported-modules '((guix build utils))
    #~(begin
        (use-modules (guix build utils) (ice-9 ftw) (ice-9 textual-ports))
        (let* ((flavor #$(string-append (wow-install-root w) "/" (wow-install-flavor w)))
               (dir #$(wow-addons-directory w))
               (wanted (list #$@(declared addons)))
               (stamp (lambda (f) (string-append dir "/" f "/.dots-addon")))
               (stamped (lambda (f)
                          (and (file-exists? (stamp f))
                               (call-with-input-file (stamp f) get-string-all)))))
          (when (file-exists? flavor)
            (mkdir-p dir)
            (for-each (lambda (f)
                        (when (and (stamped f) (not (assoc f wanted)))
                          (format #t "wow: removing ~a~%" f)
                          (delete-file-recursively (string-append dir "/" f))))
                      (scandir dir (lambda (f) (not (member f (quote ("." "..")))))))
            (for-each (lambda (entry)
                        (let ((f (car entry)) (src (cdr entry))
                              (target (string-append dir "/" (car entry))))
                          (cond ((equal? (stamped f) src) #t)
                                ((and (file-exists? target) (not (stamped f)))
                                 (format #t "wow: ~a is not from dots, leaving it~%" f))
                                (else
                                 (format #t "wow: installing ~a~%" f)
                                 (when (file-exists? target) (delete-file-recursively target))
                                 (copy-recursively src target #:log (%make-void-port "w")
                                                   #:keep-permissions? #f)
                                 (call-with-output-file (stamp f)
                                   (lambda (port) (display src port)))))))
                      wanted))))))

(define (wow-addon-services w addons)
  (list (simple-service 'wow-addons home-activation-service-type
                        (sync-addons w addons))
        (simple-service 'wow-addons-check home-files-service-type
                        (list (list ".local/bin/dots-addons" (check-script addons))))))

(define (github-repo p)
  (let ((url (origin-uri (package-source p))))
    (and (string? url)
         (string-prefix? "https://github.com/" url)
         (string-join (list-head (string-split (string-drop url 19) #\/) 2) "/"))))

(define (check-script addons)
  (shell-script "dots-addons"
                (string-append
                 "export SSL_CERT_FILE=${SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}\n"
                 "latest () { curl -4 -s -m 20 \"https://api.github.com/repos/$1/releases/latest\" | sed -n 's/^  \"tag_name\": \"\\(.*\\)\",$/\\1/p'; }\n"
                 (string-concatenate
                  (filter-map (lambda (p)
                                (let ((repo (github-repo p)))
                                  (and repo
                                       (format #f "printf '%-24s %-18s %s\\n' ~a ~a \"$(latest ~a)\"\n"
                                               (package-name p) (package-version p) repo))))
                              (delete-duplicates addons
                                                 (lambda (a b) (equal? (github-repo a) (github-repo b)))))))))
