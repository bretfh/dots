;;; Home supplies the plans. Keep just a selection and the names of effects
;;; we changed in this session. No commands are read from mutable state.
(define-module (dots desktop mode runtime)
  #:use-module (ice-9 format)
  #:use-module (ice-9 match)
  #:use-module (ice-9 ftw)
  #:use-module (ice-9 textual-ports)
  #:use-module (srfi srfi-1)
  #:export (run-modes run-session-modes))

(define (warn fmt . args)
  (apply format (current-error-port) (string-append "dots-mode: " fmt "~%") args))

(define (save-state file name keys)
  (let* ((port (mkstemp! (string-append file ".XXXXXX")))
         (tmp (port-filename port)))
    (display (string-join (cons name keys) "\n" 'suffix) port)
    (close-port port)
    (rename-file tmp file)))

(define (command-status command)
  (or (status:exit-val (system* "/bin/sh" "-c" command)) 2))

;; Actions are (name check enter leave session-local?). Missing checks are
;; supported for legacy components, but cannot establish actual state.
(define (observe action)
  (let ((check (second action)))
    (if check
        (case (command-status check)
          ((0) 'active)
          ((1) 'inactive)
          (else 'unknown))
        'unverified)))

(define (apply-action action target)
  (let* ((enable? (eq? target 'active))
         (command (if enable? (third action) (fourth action))))
    (and (zero? (command-status command))
         (or (not (second action))
             ;; Signals, process startup and Shepherd transitions can lag.
             (let retry ((attempts 10))
               (or (eq? (observe action) target)
                   (and (positive? attempts)
                        (begin (usleep 50000) (retry (1- attempts))))))))))

(define (show-status current plan owned)
  (format #t "Selected: ~a~%" current)
  (let ((ok (and plan #t)))
    (unless plan (warn "mode no longer declared: ~a" current))
    (for-each
     (lambda (action)
       (let ((state (observe action)) (key (car action)))
         (format #t "  ~a: ~a (~a)~%" key state
                 (if (member key owned) "managed" "external"))
         (unless (eq? state 'active) (set! ok #f))))
     (or plan '()))
    (for-each (lambda (key)
                (unless (assoc key (or plan '()))
                  (format #t "  ~a: pending release~%" key)
                  (set! ok #f)))
              owned)
    ok))

(define (transition actions desired original shared login? save commit)
  (let ((owned original) (undo '()))
    (define (remember keys)
      (save keys)
      (set! owned keys))
    (define (change action target)
      (let* ((key (car action))
             (before (observe action))
             (enable? (eq? target 'active)))
        (when (eq? before 'unknown) (throw 'effect-failed key 'check))
        ;; Another display acquired this effect. Take a share even when
        ;; it is already active, but never claim externally started effects.
        (when (and enable? (not (fifth action)) (member key shared)
                   (not (member key owned)))
          (remember (append owned (list key))))
        (unless (or (eq? before target)
                    (and enable? (eq? before 'unverified) (member key owned)))
          ;; Record responsibility before entering. If interrupted, the next
          ;; invocation can release a partially applied effect.
          (when (and enable? (not (member key owned)))
            (remember (append owned (list key))))
          (set! undo (cons (cons action (if enable? 'inactive 'active)) undo))
          (unless (apply-action action target)
            (throw 'effect-failed key (if enable? 'enter 'leave))))
        (unless enable? (remember (delete key owned)))))
    (define (rollback)
      (let ((ok #t))
        (for-each
         (match-lambda
           ((action . target)
            (unless (or (eq? (observe action) target) (apply-action action target))
              (warn "could not restore ~a" (car action))
              (set! ok #f))))
         undo)
        (when ok (remember original))))
    (catch #t
      (lambda ()
        ;; Drop old effects in reverse order. A shared effect stays active.
        (for-each
         (lambda (key)
           (unless (assoc key desired)
             (let ((action (assoc key actions)))
               (unless action (throw 'effect-failed key 'missing-definition))
               (if (if (fifth action) login? (member key shared))
                   (remember (delete key owned))
                   (change action 'inactive)))))
         (reverse original))
        (for-each (lambda (action) (change action 'active)) desired)
        (commit owned)
        #t)
      (lambda (key . args)
        (warn "transition failed (~a ~s), restoring previous effects" key args)
        (rollback)
        #f))))

(define* (run-session-modes tables args
                               #:optional (desktop (getenv "XDG_CURRENT_DESKTOP")))
  (let* ((ids (string-split (string-downcase (or desktop "")) #\:))
         (matching (filter (lambda (table) (member (car table) ids)) tables))
         (table (cond ((and (null? (cdr tables))
                            (or (not (caar tables)) (equal? ids '("")))) (car tables))
                      ((= (length matching) 1) (car matching))
                      (else #f))))
    (if table
        (run-modes (cdr table) args
                      (append-map (lambda (t) (filter list? (cdr t))) tables))
        (begin (warn "cannot identify a single session from XDG_CURRENT_DESKTOP=~s" desktop)
               #f))))

(define* (run-modes plans args #:optional (available plans))
  "Coordinate live effects. A new display has no owned effects."
  (define runtime (or (getenv "XDG_RUNTIME_DIR") (error "no user runtime directory")))
  (define display (basename (or (getenv "WAYLAND_DISPLAY") "console")))
  (define state (string-append runtime "/dots-mode-" display))
  (define (current)
    (if (file-exists? state)
        (string-tokenize (call-with-input-file state get-string-all))
        '("default")))
  ;; The per-display files are the ownership ledger. Under the same
  ;; lock count only other live displays, ignoring temporary state files.
  (define (other-owners)
    (define prefix "dots-mode-")
    (append-map
     (lambda (entry)
       (let* ((file (string-append runtime "/" entry))
              (peer (substring entry (string-length prefix)))
              (socket (string-append runtime "/" peer)))
         (if (and (not (string=? file state))
                  (or (string=? peer "console")
                      (eq? 'socket (false-if-exception (stat:type (stat socket)))))
                  (eq? 'regular (false-if-exception (stat:type (lstat file)))))
             (match (string-tokenize (call-with-input-file file get-string-all))
               ((_ keys ...) keys)
               (_ '()))
             '())))
     (scandir runtime (lambda (entry) (string-prefix? prefix entry)))))
  ;; Old state files contain one mode. '+' cannot occur in a declared name.
  (define (members name)
    (if (string=? name "default") '() (string-split name #\+)))
  (define (selection old request)
    (match request
      ("--login" "default")
      ("--reconcile" old)
      ((op name)
       (and (not (string=? name "default")) (assoc name plans)
            (let ((names (if (equal? op "enable")
                             (delete-duplicates (append (members old) (list name)))
                             (delete name (members old)))))
              (if (null? names) "default" (string-join names "+")))))
      (name (and (assoc name plans) name))))
  (define (combined name)
    (and name
         (let loop ((remaining (members name)) (actions '()))
           (if (null? remaining)
               (let ((unique (delete-duplicates actions)))
                 (if (= (length unique) (length (delete-duplicates (map car unique))))
                     unique
                     (begin (warn "conflicting effects in ~a" name) #f)))
               (let ((plan (assoc-ref plans (car remaining))))
                 (if (list? plan)
                     (loop (cdr remaining) (append actions plan))
                     plan))))))
  (define (switch request)
    ;; Two displays can both ask Shepherd to change a user-wide service.
    (let ((lock (open (string-append runtime "/dots-mode.lock")
                      (logior O_CREAT O_WRONLY O_CLOEXEC) #o600)))
      (dynamic-wind
        (lambda () (flock lock LOCK_EX))
        (lambda ()
          (let* ((before (current))
                 (login? (equal? request "--login"))
                 (name (selection (car before) request))
                 (plan (combined name)))
            (cond ((not plan) (warn "unknown or conflicting mode ~s" request) #f)
                  ((not (list? plan))
                   (warn "~a unavailable in this session: unsupported trait ~a" name plan) #f)
                  (else
                   (transition (append-map cdr available) plan (cdr before)
                               (other-owners) login?
                               (lambda (keys) (save-state state (car before) keys))
                               (lambda (keys) (save-state state name keys)))))))
        (lambda () (close-port lock)))))
  (match args
    (()
     (let ((selected (car (current))))
       (for-each (match-lambda
                   ((name . actions)
                    (format #t "~a ~a~a~%" (if (member name (string-split selected #\+)) "*" " ") name
                            (if (list? actions) "" (format #f " (unsupported: ~a)" actions)))))
                 (remove (lambda (p) (string-prefix? "remap/" (car p))) plans)))
     #t)
    (("--status")
     (let* ((snapshot (current))
            (name (car snapshot))
            (plan (combined name)))
       (if (and plan (not (list? plan)))
           (begin (warn "~a unavailable in this session: unsupported trait ~a" name plan) #f)
           (show-status name plan (cdr snapshot)))))
    (((or "enable" "disable") name) (switch args))
    ((name) (switch name))
    (_ (warn "usage: dots-mode [enable NAME | disable NAME | NAME | --status | --reconcile | --login]") #f)))
