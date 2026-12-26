;;; A local application can supply its entire integration from a site.
(use-modules (dots) (gnu services) (gnu home services)
             (gnu home services shepherd) (gnu services shepherd)
             (guix gexp) (gnu packages base))

(define-component clock-service <application>
  (packages (c) '("coreutils"))
  (config-files (c home)
    (list (list "clock/format" (plain-file "format" "+%H:%M\n"))))
  (services (c home)
    (list (simple-service
           'clock home-shepherd-service-type
           (list (shepherd-service
                  (provision '(clock))
                  (documentation "Write a timestamp to the service log on request.")
                  (auto-start? #f)
                  (one-shot? #t)
                  (start #~(lambda ()
                             (zero? (system* #$(file-append coreutils "/bin/date"))))))))))
  (skills (c)
    (list (skill
           (name "clock")
           (directory
            (file-union "clock-skill"
                        (list (list "SKILL.md"
                                    (plain-file "clock.md"
                                                "---
name: clock
description: Read the local time in the configured format.
---
Run `dots-home run show-clock` to print the local time.
"))))))))
  (commands (c home)
    (list (command #:name 'show-clock #:scope 'home #:description "Print the time in your format."
                  #:command "date \"$(cat ~/.config/clock/format)\""))))

(define guest (user #:name "guest" #:applications (list clock-service)))
(site #:machines (list (machine #:host "demo" #:users (list guest))))
