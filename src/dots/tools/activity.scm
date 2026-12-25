(define-module (dots tools activity)
  #:use-module (ice-9 format)
  #:export (reported))

;;; A long command that says what it is doing to Harbor's Activity: one
;;; record per owner under $XDG_STATE_HOME/harbor/activity, rewritten when it
;;; starts and when it ends.  Nothing reads them but Harbor, so a session
;;; without it only gains a small file.

(define* (reported command #:key title owner stage done safe)
  (format #f "\
dir=\"${XDG_STATE_HOME:-$HOME/.local/state}/harbor/activity\"
mkdir -p \"$dir\"
record=\"$dir/~a.lisp\"
started=$(date +%s)
printf '(:title ~s :owner ~s :state :running :stage ~s :pid %d :started %d)' $$ \"$started\" > \"$record\"
~a
status=$?
ended=$(date +%s)
if [ \"$status\" -eq 0 ]; then
  printf '(:title ~s :owner ~s :state :done :detail ~s :started %d :ended %d)' \"$started\" \"$ended\" > \"$record\"
else
  printf '(:title ~s :owner ~s :state :failed :detail \"~a stopped with status %d.\" :safe ~s :record \"exit status %d\" :started %d :ended %d)' \"$status\" \"$status\" \"$started\" \"$ended\" > \"$record\"
fi
exit \"$status\"
"
          owner
          title owner stage
          command
          title owner done
          title owner owner safe))
