;;; Site-level choices compile to Guix host services and per-user access.
(use-modules (dots)
             (gnu system) (gnu services)
             (gnu services containers) (gnu services shepherd)
             (gnu services virtualization)
             (srfi srfi-1) (srfi srfi-64))

(test-begin "host-apps")

(define vm-admin (user #:name "manager" #:applications (list vm-manager)))
(define local (user #:name "local" #:applications (list kvm)))
(define ordinary (user #:name "ordinary"))
(define vm-server
  (machine #:host "demo" #:class <guest> #:users (list vm-admin local ordinary)
           #:applications (list (vm-host #:platforms '("aarch64")))))
(test-equal "management grants only the selected login libvirt access"
  '("kvm" "libvirt") (user-groups vm-admin vm-server))
(test-equal "local QEMU needs only kvm" '("kvm") (user-groups local vm-server))
(test-equal "enabling the host grants no other login access" '() (user-groups ordinary vm-server))
(test-equal "native VM hosting does not enable foreign emulation"
  '() (component-system-services (vm-host) vm-server))
(test-error "reject an unknown platform" #t (vm-host #:platforms '("bad-platform")))
(test-error "reject a repeated platform" #t (vm-host #:platforms '("aarch64" "aarch64")))
(let ((services (operating-system-services (machine->operating-system vm-server))))
  (test-assert "headless libvirt and binfmt compose" (fold-services services))
  (for-each
   (lambda (kind)
     (test-equal (format #f "single ~a service" (service-type-name kind)) 1
       (count (lambda (s) (eq? kind (service-kind s))) services)))
   (list libvirt-service-type virtlog-service-type qemu-binfmt-service-type)))

(define share (mount-9p #:tag "music" #:target "/srv/music"))
(define media
  (machine #:host "media" #:class <guest>
           #:applications
           (list share (jellyfin #:library "/srv/music" #:requires '(mount-music)))))
(let* ((services (operating-system-services (machine->operating-system media)))
       (oci (service-value (fold-services services #:target-type oci-service-type)))
       (container (car (oci-configuration-containers oci)))
       (mount (car (service-value (car (component-system-services share media))))))
  (test-equal "9p provision follows the selected tag"
    '(mount-music) (shepherd-service-provision mount))
  (test-equal "the share waits for user file systems"
    '(user-file-systems) (shepherd-service-requirement mount))
  (test-assert "Jellyfin requires a successful mount"
    (memq (component-name share) (oci-container-configuration-requirement container)))
  (test-assert "the guest service graph composes" (fold-services services)))
(test-error "the mount tag must be a single name" #t (mount-9p #:tag "-o" #:target "/srv/music"))
(test-error "mounts cannot shadow /" #t (mount-9p #:tag "music" #:target "/"))

(test-error "reject listener conflicts" #t
  (machine->operating-system
   (machine #:host "demo" #:class <guest>
            #:applications (list (jellyfin #:library "/srv/music" #:port 8080)
                                 (guix-publish #:port 8080)))))

(define failures (test-runner-fail-count (test-runner-current)))
(test-end "host-apps")
(exit (zero? failures))
