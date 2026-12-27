;;; A disposable Guix System with the selected Home installed.
(define-module (dots build vm)
  #:use-module (gnu)
  #:use-module (gnu services desktop)
  #:use-module (gnu services guix)
  #:use-module (oop goops)
  #:use-module (dots build home)
  #:use-module (dots site user)
  #:use-module (dots site machine)
  #:use-module (dots build resolution)
  #:use-module (dots site)
  #:export (site-vm))

(define vm-bootloader
  (machine-bootloader (make <guest>)))

(define (guest-site s host)
  ;; Only this explicit target supplies a test OS to a Home-only declaration.
  ;; Keep subclasses, their methods and the original site intact.
  (let ((m (select-machine s #:host host)))
    (if (home-only? m)
        (let ((guest (shallow-clone m)))
          (slot-set! guest 'bootloader vm-bootloader)
          (slot-set! guest 'file-systems (machine-file-systems (make <guest>)))
          (slot-set! guest 'base-services %desktop-services)
          (site guest))
        s)))

(define* (site-vm s #:key (host (getenv "DOTS_HOSTNAME")) (user (getenv "DOTS_USER")))
  "Build a disposable System, optionally with the selected member's Home."
  (with-resolution
    (let* ((host (machine-host-name (select-machine s #:host host)))
           (inventory (guest-site s host))
           (m (select-machine inventory #:host host))
           (members (machine-users m))
           (login (or user (and (pair? members)
                                (if (null? (cdr members))
                                    (user-name (car members)) (getenv "USER")))))
           (home (and login (select-home inventory #:host host #:user login)))
           (os (select-system inventory #:host host)))
      (operating-system
        (inherit os)
        (bootloader vm-bootloader)
        (services
         (append (if home
                     (list (service guix-home-service-type (list (list login home))))
                     '())
                 (operating-system-user-services os)))))))
