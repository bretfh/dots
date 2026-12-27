(define-module (dots component application battlenet)
  #:use-module (srfi srfi-1)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module (guix packages)
  #:use-module (dots component shell base)
  #:use-module (dots component)
  #:use-module (dots component application browser)
  #:use-module ((dots desktop) #:select (desktop-all))
  #:use-module (dots packages games battlenet)
  #:use-module (oop goops)
  #:re-export (wow-rxp-guides wow-questie wow-questie-trace wow-questie-db-forever)
  #:export (battlenet-app wow-install))

(define-record-type* <wow-install> %wow-install make-wow-install
  wow-install?
  (root wow-install-root)
  (flavor wow-install-flavor)
  (addons wow-install-addons))

(define* (wow-install #:key root flavor (addons '()))
  "Point to an existing game installation and the add-ons managed there."
  (unless (and (string? root) (absolute-file-name? root)
               (string? flavor) (not (member flavor '("" "." "..")))
               (not (string-index flavor #\/)) (every package? addons))
    (error "invalid WoW installation" root flavor))
  (%wow-install (root root) (flavor flavor) (addons addons)))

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

;; Stable identity lets two users request the same machine-wide policy.
(define chrome-policy
  (list "opt/chrome/policies/managed/battlenet.json"
        (plain-file "battlenet.json"
                    "{\"LocalNetworkAccessAllowedForUrls\": [\"https://account.battle.net\", \"https://us.account.battle.net\"]}\n")))

(define-component battle-net <application> #:name 'battlenet
  #:slots ((wow #:init-keyword #:wow #:init-value '() #:getter installs)
           (chrome-policy? #:init-keyword #:chrome-policy? #:init-value #f
                           #:getter chrome-policy?))
  (description (c) "Battle.net with optional managed WoW add-ons.")
  (packages (c)
    (if battlenet (list battlenet)
        (error "Battle.net requires the Nonguix channel")))
  (etc-files (c home)
    (cond ((not (chrome-policy? c)) '())
          ((any (lambda (app) (is-a? app <chrome>)) (desktop-all home))
           (list chrome-policy))
          (else (error "Battle.net Chrome policy requires Chrome in this Home"))))
  (install-services (c home)
    (list (mime-defaults 'battlenet-mime 'battlenet.desktop
                         '(x-scheme-handler/battlenet x-scheme-handler/blizzard))))
  (service-inputs (c) (append-map wow-install-addons (installs c)))
  (services (c d)
    (let ((paths (map wow-addons-directory (installs c))))
      (unless (= (length paths) (length (delete-duplicates paths)))
        (error "duplicate WoW installation" paths)))
    (if (null? (installs c)) '()
        (list
         (simple-service 'wow-addons home-activation-service-type
                         #~(begin #$@(map (lambda (w) (sync-addons w (wow-install-addons w)))
                                           (installs c))))
         (simple-service 'wow-addons-check home-files-service-type
                         (list (list ".local/bin/dots-addons"
                                     (check-script (component-service-inputs c)))))))))

(define* (battlenet-app home #:key (addons '()) (flavor "_forever_") (wow '())
                        (chrome-policy? #f))
  "Install Battle.net and its URL handlers. Enabling CHROME-POLICY? permits
Chrome to contact local services from Battle.net login pages machine-wide."
  (make <battle-net> #:chrome-policy? chrome-policy?
    #:wow (if (null? addons) wow
              (cons (wow-install #:root (battlenet-wow-root home)
                                 #:flavor flavor #:addons addons) wow))))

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
