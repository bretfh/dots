(use-modules (dots))

(define guest (user #:name "guest" #:packages '("hello")))
(site (machine #:host "demo" #:users (list guest)))
