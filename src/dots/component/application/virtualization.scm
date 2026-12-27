;;; Virtual machine hosts, per-login management and guest filesystem shares.
(define-module (dots component application virtualization)
  #:use-module (dots component)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module ((gnu packages linux) #:select (util-linux+udev))
  #:use-module (gnu services)
  #:use-module (gnu services dbus)
  #:use-module (gnu services desktop)
  #:use-module (gnu services shepherd)
  #:use-module (gnu services virtualization)
  #:use-module (ice-9 regex)
  #:use-module (srfi srfi-1)
  #:export (kvm vm-manager vm-host mount-9p))

(define-component kvm <application>
  (description (c) "Run QEMU as this user with access to /dev/kvm.")
  (packages (c) '("qemu"))
  (groups (c u) '("kvm")))

(define-component vm-manager <application>
  (description (c) "Manage virtual machines as this user with virt-manager, virt-viewer and virsh.")
  (packages (c) '("virt-manager" "virt-viewer" "libvirt"))
  (groups (c u) '("kvm" "libvirt"))
  (launch (c) "virt-manager"))

(define-component libvirt-host <system-application> #:name 'vm-host
  #:slots ((platforms #:init-keyword #:platforms #:init-value '() #:getter guest-platforms))
  (description (c)
    (string-append "Run the local libvirt QEMU daemon and virtlogd."
                   (if (null? (guest-platforms c)) ""
                       (string-append " Emulate " (string-join (guest-platforms c) ", ")
                                      " binaries with binfmt_misc."))))
  (system-dependencies (c)
    (list dbus-root-service-type elogind-service-type polkit-service-type
          libvirt-service-type virtlog-service-type))
  (system-services (c m)
    (if (null? (guest-platforms c)) '()
        (list (service qemu-binfmt-service-type
                       (qemu-binfmt-configuration
                        (platforms (apply lookup-qemu-platforms (guest-platforms c)))))))))

(define* (vm-host #:key (platforms '()))
  "Run libvirt locally. PLATFORMS optionally enables transparent emulation
of foreign binaries in addition to running VMs. Give selected users vm-manager."
  (unless (and (list? platforms) (every string? platforms)
               (= (length platforms) (length (apply lookup-qemu-platforms platforms))))
    (error "expected distinct, supported QEMU platform names" platforms))
  (make <libvirt-host> #:platforms platforms))

;; Only services that need the share depend on it. A missing virtio tag
;; must not prevent the guest from booting or expose an empty library.
(define-component virtio-share <system-application> #:name 'mount-9p
  #:slots ((tag #:init-keyword #:tag #:getter share-tag)
           (target #:init-keyword #:target #:getter share-target)
           (read-only? #:init-keyword #:read-only? #:getter share-read-only?))
  (description (c)
    (format #f "Mount the ~a virtio 9p share at ~a (~a). Require ~a in dependent services."
            (share-tag c) (share-target c)
            (if (share-read-only? c) "read-only" "read-write") (component-name c)))
  (system-services (c m)
    (let ((id (component-name c))
          (target (share-target c))
          (tag (share-tag c))
          (options (if (share-read-only? c)
                       "trans=virtio,version=9p2000.L,ro"
                       "trans=virtio,version=9p2000.L,rw")))
      (list (simple-service
             id shepherd-root-service-type
             (list
              (shepherd-service
               (provision (list id))
               (requirement '(user-file-systems))
               (documentation (component-description c))
               (start #~(lambda _
                          (mkdir-p #$target)
                          (zero? (system* #$(file-append util-linux+udev "/bin/mount")
                                          "-t" "9p" "-o" #$options #$tag #$target))))
               (stop #~(lambda _
                         (not (zero? (system* #$(file-append util-linux+udev "/bin/umount")
                                              #$target))))))))))))

(define* (mount-9p #:key tag target (read-only? #t))
  "Mount TAG at TARGET in a guest. Require mount-TAG from services using it."
  (unless (and (string? tag) (string-match "^[a-zA-Z0-9][a-zA-Z0-9._-]*$" tag)
               (boolean? read-only?)
               (string? target) (absolute-file-name? target)
               (not (any (lambda (part) (member part '("" "." "..")))
                         (cdr (string-split target #\/)))))
    (error "expected a 9p tag, absolute mount directory and boolean read-only?" tag target read-only?))
  (make <virtio-share> #:name (symbol-append 'mount- (string->symbol tag))
        #:tag tag #:target target #:read-only? read-only?))
