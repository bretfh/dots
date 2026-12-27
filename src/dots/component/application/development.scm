;;; Development tools may be used with or without a graphical session.
(define-module (dots component application development)
  #:use-module (oop goops)
  #:use-module (gnu services)
  #:use-module (gnu home services ssh)
  #:use-module (dots component)
  #:use-module (dots component import)
  #:export (common-lisp <common-lisp> guile-development clojure-development ssh-client))

(define-component common-lisp <application>
  #:slots ((libraries #:init-keyword #:libraries #:init-value '() #:getter libraries))
  (description (c) "SBCL, ASDF and Slynk, with optional Guix libraries and site source registries.")
  (launch (c) "sbcl")
  (packages (c) (append '("sbcl" "sbcl-slynk") (libraries c)))
  (inputs (c)
    (config-inputs c #:files '("source-registry.conf" "asdf-output-translations.conf")
                   #:trees '(("source-registry.conf.d" ".conf")
                             ("asdf-output-translations.conf.d" ".conf")))))

(define-component guile-development <application>
  (description (c) "Guile with Readline, colored output and an Ares REPL.")
  (launch (c) "guile")
  (packages (c) '("guile" "guile-colorized" "guile-readline" "guile-ares-rs")))

(define-component clojure-development <application>
  (description (c) "Clojure runtime and command-line tools.")
  (launch (c) "clojure")
  (packages (c) '("clojure-tools" "clojure")))

(define-component ssh-client <application>
  (description (c) "OpenSSH and a login agent. Use ssh-add to load identities.")
  (launch (c) "ssh")
  (packages (c) '("openssh"))
  (services (c home)
    (list (service home-ssh-agent-service-type))))
