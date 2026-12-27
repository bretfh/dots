(define-module (dots component application hardware)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services dbus)
  #:use-module (gnu services networking)
  #:use-module ((gnu packages) #:select (specification->package))
  #:use-module (dots component)
  #:export (external-display network-tools <network-tools>))

(define-component external-display <application>
  (description (c) "Adjust an external monitor through DDC/CI, including i2c access.")
  (packages (c) '("ddcutil"))
  (launch (c) "ddcutil")
  (groups (c user) '("i2c"))
  (system-services (c machine)
    (list (udev-rules-service 'ddcutil (specification->package "ddcutil")))))

;; Only a site explicitly requesting scans from a sessionless Shepherd
;; process should authorize netdev members outside the active session.
(define background-scan-rule
  (file-union "nm-wifi-scan-polkit"
    `(("share/polkit-1/rules.d/10-nm-wifi-scan.rules"
       ,(plain-file "wifi-scan.rules"
          "polkit.addRule(function(action, subject) {
    if (action.id == \"org.freedesktop.NetworkManager.wifi.scan\" &&
        subject.isInGroup(\"netdev\")) {
        return polkit.Result.YES;
    }
});
")))))

(define background-scan-service
  (simple-service 'nm-wifi-scan-polkit polkit-service-type (list background-scan-rule)))

(define-component network-tools <application>
  #:slots ((background? #:init-keyword #:background-scan? #:init-value #f #:getter background?))
  (description (c) "NetworkManager command line and applet. Background scans require explicit authorization.")
  (launch (c) "nm-applet")
  (packages (c) '("network-manager" "network-manager-applet"))
  (groups (c user) '("netdev"))
  (system-dependencies (c) (list network-manager-service-type))
  (system-services (c machine)
    (if (background? c) (list background-scan-service) '())))
