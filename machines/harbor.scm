(add-to-load-path (dirname (dirname (current-filename))))
(use-modules (gnu) (guix gexp) (gnu services) (gnu services guix)
             (dots site) (dots machine) (dots user) (dots desktop)
             (users bfh))
(use-service-modules desktop xorg)

(define %framework (machine-named machines "framework"))
(define %bfh (car (machine-users %framework)))

(define %harbor-is-the-session
  (plain-file "bfh-accounts" "[User]\nSession=harbor\nSystemAccount=false\n"))

(operating-system
  (host-name "harbor")
  (timezone "Etc/UTC")
  (locale "en_US.utf8")
  (bootloader (bootloader-configuration
               (bootloader grub-bootloader)
               (targets '("/dev/vda"))))
  (file-systems (cons (file-system
                        (mount-point "/")
                        (device "/dev/vda1")
                        (type "ext4"))
                      %base-file-systems))
  (users (cons (user-account
                (inherit (user->account %bfh %framework))
                (password ""))
               %base-user-accounts))
  (groups (append (machine-groups %framework) %base-groups))
  (packages (append (desktop-sessions (user-desktop %bfh %framework))
                    %base-packages))
  (services
   (cons*
    (service guix-home-service-type
             `(("bfh" ,(machine-home %framework %bfh))))
    (simple-service 'bfh-session-choice activation-service-type
                    #~(begin
                        (mkdir-p "/var/lib/AccountsService/users")
                        (copy-file #$%harbor-is-the-session
                                   "/var/lib/AccountsService/users/bfh")))
    (modify-services %desktop-services
      (gdm-service-type
       config => (gdm-configuration
                  (inherit config)
                  (auto-login? #t)
                  (default-user "bfh")
                  (auto-suspend? #f)
                  (wayland? #t)))))))
