(define-module (dots desktop picker wofi)
  #:use-module (dots component)
  #:export (<wofi> wofi))

(define-component wofi <picker>
  (description (c) "Wofi launches desktop entries in drun mode.")
  (launch (c) "wofi --show=drun"))
