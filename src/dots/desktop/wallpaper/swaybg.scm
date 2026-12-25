(define-module (dots desktop wallpaper swaybg)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:export (<swaybg> swaybg))

(define-component swaybg <wallpaper>
  #:slots ((command #:init-keyword #:command #:init-value "swaybg -c '#202020'"
                    #:getter wallpaper-command)
           (assets #:init-keyword #:assets #:init-value '() #:getter wallpaper-assets))
  (description (c) "Display a background or run a site wallpaper command.")
  (launch (c) (wallpaper-command c))
  (config-files (c d)
    (map (lambda (entry)
           (list (car entry) (apply desktop-asset d (cdr entry))))
         (wallpaper-assets c))))
