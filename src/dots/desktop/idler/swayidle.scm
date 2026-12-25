;;; swayidle -- locks the session on idle and before sleep. It does not know
;;; what a lock screen is; it asks the desktop what fills the lock role.

(define-module (dots desktop idler swayidle)
  #:use-module (oop goops)
  #:use-module (ice-9 format)
  #:use-module (guix gexp)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module ((dots desktop profile base) #:select (profile-effect))
  #:export (<swayidle> swayidle))

(define session-state
  "dir=${XDG_RUNTIME_DIR:?}/dots-idle-${WAYLAND_DISPLAY:?}
")

;; The lock itself and before-sleep stay available while gaming. Give each
;; new swayidle its own marker, even if a display name has been reused.
(define idle-script
  (string-append
   "set -eu\n" session-state
   "mkdir -p \"$dir\"
export DOTS_AWAKE=\"$dir/awake-$$\"
rm -f \"$DOTS_AWAKE\"
echo $$ > \"$dir/pid\"
exec swayidle -w timeout \"$1\" \"test -f \\\"\\$DOTS_AWAKE\\\" || $2\" before-sleep \"$2\"
"))

(define (idle-action command)
  (string-append session-state
                 "read -r pid < \"$dir/pid\" || exit 2
pgrep -x -F \"$dir/pid\" swayidle >/dev/null || exit 2
marker=\"$dir/awake-$pid\"
" command))

(define-component swayidle <idle>
  #:slots ((timeout #:init-keyword #:timeout #:init-value 600 #:getter swayidle-timeout))
  (description (c)
    (string-append "Lock after " (number->string (swayidle-timeout c))
                   " seconds and before sleep. Staying awake skips only the timeout."))
  (packages (c) '("swayidle" "procps"))
  (launch (c) "sh ~/.config/swayidle/start")
  (config-files (c d) (list (list "swayidle/start" (plain-file "start-idle" idle-script))))
  (trait (c trait desktop)
    (and (eq? trait 'awake) (component-autostart c desktop)
         (profile-effect
          (check (idle-action "test -f \"$marker\""))
          (enter (idle-action "touch \"$marker\""))
          (leave (idle-action "rm -f \"$marker\""))
          (session-local? #t))))
  (uses (c d)
    (list (list 'lock "On idle and before sleep"
                (and=> (desktop-external d 'lock) component-command))))
  (autostart (c desktop)
    (let ((lock (action-command (component-uses c desktop) 'lock))
          (timeout (swayidle-timeout c)))
      (unless (and (exact-integer? timeout) (positive? timeout))
        (error "expected a positive idle timeout" timeout))
      (and lock (format #f "~a ~a ~a" (component-launch c) timeout (shell-word lock))))))
