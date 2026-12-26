;;; A headless account can own a Shepherd device service without a mode.
(use-modules (dots))

(define keys
  (remap (name 'keys) (vendor "0000") (product "0000")
         (device "/dev/input/by-id/dots-test-keys")
         (keys '((1 . kp1)))))

(define guest (user #:name "guest" #:remaps (list keys)))

(site #:machines (list (machine #:host "demo" #:class <guest> #:users (list guest))))
