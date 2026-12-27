;;; Optional hardware support. Selecting a game alone changes no device permissions.
(define-module (dots component application gaming)
  #:use-module (dots component)
  #:use-module (dots build channels)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services linux)
  #:use-module (oop goops)
  #:export (redragon ntsync))

(define redragon-rule
  (udev-rules-service 'redragon-hidraw
                      (udev-rule "60-redragon-hidraw.rules"
                                 "SUBSYSTEM==\"hidraw\", ATTRS{idVendor}==\"04d9\", ATTRS{idProduct}==\"fc5e\", TAG+=\"uaccess\"\n")))

(define-component redragon <application> #:name 'redragon-mouse
  (description (c) "Configure a Redragon M901-K via Proton. Grants hidraw access to the active local user.")
  (packages (c)
    (unless (nonguix-available?)
      (error "Redragon Mouse requires the Nonguix channel"))
    (list (module-ref (resolve-interface '(dots packages sysutils redragon)) 'redragon-mouse)))
  (system-services (c machine) (list redragon-rule)))

(define-component ntsync <system-application>
  (description (c) "Load the ntsync module and permit all local users to open /dev/ntsync.")
  (system-services (c machine)
    (list (simple-service 'ntsync kernel-module-loader-service-type '("ntsync"))
          (udev-rules-service 'ntsync
                              (udev-rule "60-ntsync.rules" "KERNEL==\"ntsync\", MODE=\"0666\"\n")))))
