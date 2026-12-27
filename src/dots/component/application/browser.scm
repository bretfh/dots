;;; Applications contribute to Guix Home's one mimeapps.list.
(define-module (dots component application browser)
  #:use-module (dots component)
  #:use-module (gnu home services)
  #:use-module (gnu home services xdg)
  #:use-module (guix gexp)
  #:use-module (gnu services)
  #:use-module (oop goops)
  #:export (mime-defaults <chrome> chrome <evince> evince))

(define (mime-defaults name desktop types)
  "Make a Guix Home service associating TYPES with DESKTOP, a .desktop ID."
  (simple-service name home-xdg-mime-applications-service-type
                  (home-xdg-mime-applications-configuration
                   (default (map (lambda (type) (cons type desktop)) types)))))

(define web-types
  '(text/html x-scheme-handler/http x-scheme-handler/https
    x-scheme-handler/about x-scheme-handler/unknown))

;; Nonguix's launcher omits %U. Guix's xdg-desktop-entry changes the
;; case-sensitive MimeType key to Mimetype, so install this entry as data.
(define chrome-entry
  (plain-file "chrome.desktop"
              (string-append "[Desktop Entry]\n"
                             "Type=Application\nName=Google Chrome\n"
                             "Exec=google-chrome %U\nIcon=google-chrome\n"
                             "NoDisplay=true\nMimeType="
                             (string-join (map symbol->string web-types) ";" 'suffix)
                             "\n")))

(define-component chrome <application>
  #:slots ((default? #:init-keyword #:default? #:init-value #t #:getter chrome-default?))
  (description (c) "Google Chrome from Nonguix. Use #:default? #f to keep existing URL handlers.")
  ;; Resolve the package only for sites that select Chrome.
  (packages (c) '("google-chrome-stable" "xdg-utils"))
  (launch (c) "google-chrome")
  (services (c home)
    (if (chrome-default? c)
        (list (mime-defaults 'chrome-mime 'chrome.desktop web-types)
              (simple-service 'chrome-entry home-xdg-data-files-service-type
                              (list (list "applications/chrome.desktop" chrome-entry))))
        '())))

(define-component evince <application>
  #:slots ((default? #:init-keyword #:default? #:init-value #t #:getter evince-default?))
  (description (c) "Evince PDF viewer. Use #:default? #f to keep the existing PDF handler.")
  (services (c home)
    (if (evince-default? c)
        (list (mime-defaults 'evince-mime 'org.gnome.Evince.desktop '(application/pdf)))
        '())))
