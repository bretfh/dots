;;; A Guix channel is compiled in isolation. Check the user's module path
;;; when the profile loads, since the compiler cannot see sibling channels.
(define-module (dots build channels)
  #:export (nonguix-available?))

(define (nonguix-available?)
  (and (search-path %load-path "nonguix/licenses.scm") #t))
