(use-modules (dots) (oop goops))

(define guest
  (user #:name "guest" #:applications (list (make <emacs> #:daemon? #t))))

(site (machine #:class <guest> #:host "demo" #:users (list guest)))
