;;; Keep the display manager's native Exec and pass its selected login
;;; the user's variable changes. No user's values go in the System package.
(define-module (dots desktop login)
  #:use-module (dots desktop)
  #:use-module (dots component)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (gnu packages bash)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix build-system trivial)
  #:use-module (ice-9 regex)
  #:use-module (srfi srfi-1)
  #:export (session-overrides session-files login-package))

(define (file-name s)
  (let ((name (symbol->string (component-name s))))
    (unless (string-match "^[A-Za-z0-9_-]+$" name) (error "invalid session name" name))
    (string-append "dots/sessions/" name ".sh")))

(define (session-overrides d s)
  "Compute only differences from the ordinary Home login."
  (let ((base (desktop-environment d)) (selected (session-environment d s)))
    (filter-map
     (lambda (key)
       (let ((value (assoc-ref selected key)))
         (and (not (equal? value (assoc-ref base key)))
              (begin
                (unless (string-match "^[a-zA-Z_][a-zA-Z_0-9]*$" key)
                  (error "invalid session variable" key))
                (if value (string-append "export " key "=" (shell-word value) "\n")
                    (string-append "unset " key "\n"))))))
     (delete-duplicates (map car (append base selected))))))

(define (session-files d)
  (filter-map
   (lambda (s)
     (let ((lines (session-overrides d s)))
       (and (pair? lines) (list (file-name s)
                                (plain-file "session.sh" (string-concatenate lines))))))
   (desktop-compositors d)))

(define (login-package pkg session)
  "Preserve PKG's native programs and prefix its X11 or Wayland login entries."
  (let ((rel (file-name session)))
    (package
      (inherit pkg)
      (source #f)
      (build-system trivial-build-system)
      (inputs '()) (native-inputs '())
      (arguments
       (list #:modules '((guix build utils))
             #:builder
             #~(begin
                 (use-modules (guix build utils) (ice-9 ftw))
                 (define (link-others sub skip)
                   (let ((from (string-append #$pkg sub))
                         (to (string-append #$output sub)))
                     (mkdir-p to)
                     (for-each
                      (lambda (n)
                        (symlink (string-append from "/" n) (string-append to "/" n)))
                      (scandir from (lambda (n) (not (member n (list "." ".." skip))))))))
                 (let* ((start (string-append #$output "/dots-session"))
                       (kind (if (file-exists? (string-append #$pkg "/share/wayland-sessions"))
                                 "wayland-sessions" "xsessions"))
                       (dir (string-append "/share/" kind)))
                   (link-others "" "share")
                   (link-others "/share" kind)
                   (copy-recursively (string-append #$pkg dir) (string-append #$output dir))
                   (call-with-output-file start
                     (lambda (port)
                       (format port "#!~a/bin/sh~%file=\"$HOME/.config/~a\"~%if test -f \"$file\"; then . \"$file\"; fi~%exec \"$@\"~%"
                               #$bash-minimal #$rel)))
                   (chmod start #o555)
                   (for-each (lambda (file)
                               (chmod file #o644)
                               (substitute* file (("^Exec=") (string-append "Exec=" start " "))))
                             (find-files (string-append #$output dir) "\\.desktop$")))))))))
