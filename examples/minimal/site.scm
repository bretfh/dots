(use-modules (dots))

(define guest (user #:name "guest" #:packages '("hello")))
(site #:machines (list (machine #:host "demo" #:users (list guest))))
