(define-module (dots component application freefall)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots component agent base)
  #:use-module (dots packages www freefall)
  #:export (freefall))

(define-component freefall <application>
  (description (c) "Provides the Freefall client and its Emacs interface.")
  (launch (c) "freefall")
  (packages (c) (list freefall-skydive emacs-freefall)))
