;;; guix repl tests/mode.scm. Only fake commands are on the child's PATH.
(add-to-load-path (string-append (getcwd) "/src"))
(use-modules (srfi srfi-64) (srfi srfi-1) (ice-9 textual-ports)
             ((guix build utils) #:select (delete-file-recursively which))
             (dots desktop) (dots desktop mode base) (dots desktop mode runtime)
             (dots desktop notifier mako) (dots desktop idler swayidle)
             (dots desktop lock gtklock) (dots desktop theme ef-dream))

(define gaming
  (mode (name 'gaming) (traits '(quiet awake))
           (remaps (list (remap (name 'test) (vendor "0000") (product "0000")
                                (device "/dev/null") (keys '()))))))
(define d
  (desktop (theme ef-dream) (notifiers (list mako))
           (idlers (list swayidle)) (locks (list gtklock))
           (modes (list gaming (mode (name 'focus) (traits '(quiet)))))))
(define plans (mode-plans d))
(define (run . args) (run-modes plans args))

(define stub "#!/bin/sh
case ${0##*/}:$1 in
  makoctl:mode)
    case $2 in
      -a) echo quiet >> log; touch quiet;;
      -r) echo loud >> log; rm -f quiet;;
      *) if test -f unavailable; then exit 2; fi
         echo default; if test -f quiet; then echo do-not-disturb; fi;;
    esac;;
  pgrep:*) test ! -f daemon-missing;;
  herd:remap-state) if test -f remap; then echo active; else echo inactive; fi;;
  herd:start) echo start >> log
              if test -f fail; then exit 1; fi
              if test ! -f ignored; then touch remap; fi;;
  herd:stop) echo stop >> log
             if test -f stubborn; then exit 1; fi
             rm -f remap;;
  *) exit 2;;
esac
")

(define (put file text)
  (call-with-output-file file (lambda (port) (display text port))))
(define state "dots-mode-wayland-0")
(define awake "dots-idle-wayland-0/awake-123")
(define (selected) (car (string-tokenize (call-with-input-file state get-string-all))))
(define (events) (call-with-input-file "log" get-string-all))

(define (exercise)
  (test-error "unhandled selection" #t (mode-plan (mode (name 'bad) (traits '(typo))) d))
  (test-error "default reserved" #t
    (mode-plans (desktop (inherit d) (modes (list (mode (name 'default)))))))
  (test-error "duplicate effect" #t (mode-plan (mode (name 'bad) (traits '(quiet quiet))) d))
  (test-assert "default before first use" (run "--status"))
  (test-assert "status is read-only" (not (file-exists? ".local")))
  (test-assert "invalid selection" (not (run "../gaming")))
  (test-assert "initial login" (run "--login"))
  (let* ((missing (remap (name 'missing) (vendor "0000") (product "0000")
                         (device "/dev/input/dots-test-no-such-device") (keys '())))
         (p (mode (name 'absent) (traits '(quiet awake)) (remaps (list missing))))
         (bad (mode-plans (desktop (inherit d) (modes (list p))))))
    (test-assert "missing device rejects an otherwise successful service start"
      (not (run-modes bad '("absent"))))
    (test-assert "missing input rolls back quiet and awake before running Kanata"
      (and (equal? (events) "quiet\nloud\n") (not (file-exists? awake))
           (equal? "default" (selected))))
    (put "log" ""))
  (test-assert "optional effects are omitted only when unsupported"
    (equal? (assoc-ref plans "focus")
            (cdr (mode-plan (mode (name 'work) (traits '(quiet))
                                    (optional-traits '(unsupported))) d))))
  (let* ((action (last (assoc-ref plans "gaming")))
         (manual (car action))
         (table (cons (list manual action) plans)))
    (define (select op name) (run-modes table (list op name)))
    (for-each
     (lambda (first second)
       (test-assert "direct and mode requests can be released in either order"
         (and (select "enable" first) (select "enable" second)
              (select "disable" first) (file-exists? "remap")
              (select "disable" second) (not (file-exists? "remap")))))
     (list manual "gaming") (list "gaming" manual)))
  (test-assert "shared quiet survives release of gaming"
    (and (run "enable" "gaming") (run "enable" "focus")
         (run "disable" "gaming") (equal? (selected) "focus")
         (file-exists? "quiet") (not (file-exists? awake)) (not (file-exists? "remap"))
         (not (run "enable" "unknown")) (run "--status")
         (run "disable" "focus") (not (file-exists? "quiet"))))
  (put "log" "")
  (let ((sessions (list (cons "niri" plans) '("native" ("default") ("gaming" . awake)))))
    (test-assert "reject unknown session" (not (run-session-modes sessions '("gaming") "other")))
    (test-assert "reject ambiguous session" (not (run-session-modes sessions '("gaming") "niri:native")))
    (test-assert "reject unsupported mode" (not (run-session-modes sessions '("gaming") "Native")))
    (test-equal "unavailable requests leave selection alone" "default" (selected))
    (test-assert "switch by XDG session" (run-session-modes sessions '("gaming") "GNOME:Niri")))
  (test-equal "enter in declaration order" "quiet\nstart\n" (events))
  (test-assert "timeout paused on this display" (file-exists? awake))
  (setenv "WAYLAND_DISPLAY" "wayland-1")
  (test-assert "other login" (run "--login"))
  (test-assert "first login is still awake" (file-exists? awake))
  (test-equal "first login keeps selection" "gaming" (selected))
  (setenv "WAYLAND_DISPLAY" "wayland-0")
  (put "daemon-missing" "")
  (test-assert "absent daemon cannot prove inhibition" (not (run "--status")))
  (delete-file "daemon-missing")
  (test-assert "effective" (run "--status"))
  (put "log" "")
  (test-assert "reselect" (run "gaming"))
  (test-equal "no repeated transitions" "" (events))
  (delete-file "remap")
  (test-assert "drift reported" (not (run "--status")))
  (test-assert "repair drift" (run "--reconcile"))
  (test-equal "repair only missing effect" "start\n" (events))
  (put "log" "")
  (test-assert "shared trait" (run "focus"))
  (test-equal "reverse order, shared effect unchanged" "stop\n" (events))
  (test-assert "timeout resumed" (not (file-exists? awake)))
  (test-assert "release" (run "default"))
  (put "quiet" "")
  (run "gaming")
  (run "default")
  (test-assert "external quiet survives" (file-exists? "quiet"))
  (delete-file "quiet")
  (for-each
   (lambda (fault)
     (put fault "")
     (test-assert (string-append "failed enter: " fault) (not (run "gaming")))
     (test-equal "failed switch keeps selection" "default" (selected))
     (test-assert "previous actions reversed"
       (not (or (file-exists? "quiet") (file-exists? awake))))
     (delete-file fault))
   '("fail" "ignored" "unavailable"))
  (run "gaming")
  (put "stubborn" "")
  (test-assert "failed leave" (not (run "default")))
  (test-equal "failed leave retains selection" "gaming" (selected))
  (delete-file "stubborn")
  (put "log" "")
  (test-assert "reset on next login" (run "--login"))
  (test-equal "new session owns idle startup" "stop\nloud\n" (events))
  (test-equal "login resets selection" "default" (selected))
  (delete-file awake)
  (run "gaming")
  (test-assert "only runtime state, no Home profile tree"
    (and (not (file-exists? ".local")) (eq? 'regular (stat:type (lstat state)))))
  (test-assert "the state contains names only"
    (equal? (string-tokenize (call-with-input-file state get-string-all))
            '("gaming" "quiet/mako" "awake/swayidle" "remap/test")))
  (test-assert "release all managed effects" (run "default"))
  (test-assert "no old effects left"
    (not (or (file-exists? "remap") (file-exists? "quiet") (file-exists? awake))))
  (run "focus")
  (put "fail" "")
  (test-assert "leave followed by failed enter"
    (not (run-modes (cons (list "only-remap" (last (assoc-ref plans "gaming"))) plans)
                       '("only-remap"))))
  (test-assert "old effect restored" (file-exists? "quiet"))
  (test-equal "old selection restored" "focus" (selected))
  (delete-file "fail")
  (run "default")
  ;; Real UNIX socket paths make each display independently identifiable.
  (let ((one (socket AF_UNIX SOCK_STREAM 0)) (two (socket AF_UNIX SOCK_STREAM 0)))
    (bind one AF_UNIX "wayland-0")
    (bind two AF_UNIX "wayland-1")
    (mkdir "dots-idle-wayland-1")
    (put "dots-idle-wayland-1/pid" "123\n")
    (put "log" "")
    (test-assert "first display enters" (run "gaming"))
    (setenv "WAYLAND_DISPLAY" "wayland-1")
    (test-assert "second display joins" (run "gaming"))
    (test-equal "start shared effects once" "quiet\nstart\n" (events))
    (setenv "WAYLAND_DISPLAY" "wayland-0")
    (test-assert "release first display" (run "default"))
    (test-assert "other owner retains remap, quiet and its own idle state"
      (and (file-exists? "remap") (file-exists? "quiet")
           (not (file-exists? awake)) (file-exists? "dots-idle-wayland-1/awake-123")))
    (setenv "WAYLAND_DISPLAY" "wayland-1")
    (test-assert "second display status" (run "--status"))
    (test-assert "release last display" (run "default"))
    (test-equal "stop shared effects once" "quiet\nstart\nstop\nloud\n" (events))
    (close-port one)
    (close-port two)))

(define tmp (mkdtemp "/tmp/dots-mode-test-XXXXXX"))
(define cwd (getcwd))
(test-begin "modes")
(define runner (test-runner-current))
(dynamic-wind
  (lambda ()
    (chdir tmp)
    (setenv "HOME" tmp)
    (setenv "XDG_RUNTIME_DIR" tmp)
    (setenv "WAYLAND_DISPLAY" "wayland-0")
    (mkdir "dots-idle-wayland-0")
    (put "dots-idle-wayland-0/pid" "123\n")
    (for-each (lambda (cmd) (symlink (which cmd) cmd)) '("grep" "id" "touch" "rm"))
    (for-each (lambda (cmd) (put cmd stub) (chmod cmd #o700))
              '("herd" "makoctl" "pgrep"))
    (setenv "PATH" tmp))
  exercise
  (lambda () (chdir cwd) (delete-file-recursively tmp)))
(test-end "modes")
(exit (zero? (test-runner-fail-count runner)))
