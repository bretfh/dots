;;; Exercise Guix's service composition without needing a Nonguix checkout.
(use-modules (dots) (dots desktop)
             (dots component application browser)
             (dots component application battlenet)
             (dots component application gaming)
             (gnu home) (gnu home services xdg) (gnu services)
             (guix gexp) (oop goops) (srfi srfi-1) (srfi srfi-64))
(test-begin "browser")
(define runner (test-runner-current))

(define net (battlenet-app "/home/demo" #:chrome-policy? #t))
(define programs (list chrome evince net redragon))
(define login (user #:name "demo" #:applications programs))
(define host (machine #:class <guest> #:host "demo" #:users (list login)
                      #:applications (list ntsync)))
(define home (user-components login host))
(define services (desktop-services home))
(define mime
  (fold-services (home-environment-services (home-environment (services services)))
                 #:target-type home-xdg-mime-applications-service-type))
(define defaults
  ((@@ (gnu home services xdg) home-xdg-mime-applications-configuration-default)
   (service-value mime)))
(test-equal "independent handlers share Guix Home's MIME configuration"
  '(chrome.desktop chrome.desktop org.gnome.Evince.desktop battlenet.desktop battlenet.desktop)
  (map (lambda (type) (assq-ref defaults type))
       '(text/html x-scheme-handler/https application/pdf
         x-scheme-handler/battlenet x-scheme-handler/blizzard)))
(test-equal "install without changing defaults" '()
  (append-map (lambda (app) (component-services app home))
              (list (make <chrome> #:default? #f) (make <evince> #:default? #f))))
(test-assert "the launcher is owned by the selected browser"
  (member "google-chrome-stable" (component-packages chrome)))
(define entry
  (find (lambda (s) (eq? 'chrome-entry (service-type-name (service-kind s)))) services))
(test-assert "the desktop entry preserves URL arguments and case-sensitive keys"
  (let ((text (plain-file-content (cadar (service-value entry)))))
    (and (string-contains text "Exec=google-chrome %U\n")
         (string-contains text "MimeType=text/html;"))))
(test-equal "Battle.net does not grant permissions by default" '()
  (component-etc-files (battlenet-app "/home/demo") home))
(test-error "machine policy without Chrome is an invalid choice" #t
  (component-etc-files net (desktop (inherit default-desktop) (applications (list net)))))
(test-equal "the opted-in login contributes one policy"
  '("opt/chrome/policies/managed/battlenet.json") (map car (desktop-etc-files home)))
(test-equal "redragon selects the configurator" "redragon-mouse" (component-launch redragon))
(test-equal "the hardware rule is a System service" 1
  (length (component-system-services redragon host)))
(test-equal "ntsync provides a module and a device rule" 2
  (length (component-system-services ntsync host)))
(test-end "browser")
(exit (zero? (test-runner-fail-count runner)))
