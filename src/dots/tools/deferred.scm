(define-module (dots tools deferred)
  #:use-module (srfi srfi-9)
  #:use-module (guix gexp)
  #:use-module (guix store)
  #:export (deferred-text-file))

(define-record-type <deferred-text-file>
  (deferred-text-file name thunk)
  deferred-text-file?
  (name  deferred-text-file-name)
  (thunk deferred-text-file-thunk))

(define-gexp-compiler (deferred-text-file-compiler (file <deferred-text-file>) system target)
  (text-file (deferred-text-file-name file) ((deferred-text-file-thunk file))))
