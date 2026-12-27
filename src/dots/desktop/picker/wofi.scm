(define-module (dots desktop picker wofi)
  #:use-module (oop goops)
  #:use-module (dots command)
  #:use-module (dots component)
  #:export (<wofi> wofi))

(define-component wofi <picker>
  (commands (c d)
    (cons (command #:name 'pick-command #:description "Search commands in this session."
                   #:command "dots-home menu | wofi --dmenu | dots-home choose")
          (next-method)))
  (description (c) "Wofi launches desktop entries in drun mode.")
  (launch (c) "wofi --show=drun"))
