(define-module (dots desktop mode base)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (gnu packages)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (dots component)
  #:use-module (dots command)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots desktop)
  #:use-module (ice-9 regex)
  #:export (mode mode? mode-name mode-effect mode-commands remap-commands
            mode-traits optional-traits mode-remaps
            remap remap? remap-name remap-vendor remap-product remap-device remap-keys
            mode-effect? mode-plan mode-plans mode-resolution session-mode-plans
            mode-services mode-udev-rules))

(define-record-type* <mode> mode make-mode
  mode?
  (name   mode-name)
  (optional-traits optional-traits (default '()))
  (traits mode-traits (default '()))
  (remaps mode-remaps (default '())))

;; A probe exits 0 when the effect holds, 1 when absent, and >1 on error.
;; Session-local processes are started by the new compositor on login.
(define-record-type* <mode-effect> mode-effect make-mode-effect
  mode-effect?
  (check effect-check)
  (enter effect-enter)
  (leave effect-leave)
  (session-local? effect-session-local? (default #f)))

(define-record-type* <remap> remap make-remap
  remap?
  (name    remap-name)
  (vendor  remap-vendor)
  (product remap-product)
  (device  remap-device)
  (keys    remap-keys))

(define (label x) (if (symbol? x) (symbol->string x) x))

(define (checked-name name)
  (let ((s (label name)))
    (unless (and (string? s) (string-match "^[A-Za-z0-9_][A-Za-z0-9_.-]*$" s))
      (error "invalid mode or effect name" name))
    s))

(define (remap-service-name r)
  (string->symbol (string-append "remap-" (checked-name (remap-name r)))))

(define (kanata-config r)
  (plain-file (string-append "kanata-" (label (remap-name r)) ".kbd")
              (format #f "(defcfg~%  linux-dev ~a~%  process-unmapped-keys no)~%~%(defsrc~{ ~a~})~%~%(deflayer ~a~{ ~a~})~%"
                      (remap-device r)
                      (map (compose label car) (remap-keys r))
                      (label (remap-name r))
                      (map (compose label cdr) (remap-keys r)))))

(define (remap-shepherd-service r)
  (shepherd-service
   (provision (list (remap-service-name r)))
   (documentation (string-append "kanata for " (label (remap-name r))))
   (auto-start? #f)
   ;; Never loop on a disconnected device. Reconcile after reconnecting.
   (respawn? #f)
   (actions
    (list (shepherd-action
           (name 'remap-state)
           (documentation "Print the current remap state for dots-mode.")
           (procedure #~(lambda (running)
                          (display (if running "active\n" "inactive\n"))
                          #t)))))
   (start #~(make-forkexec-constructor
             (list #$(file-append (specification->package "kanata") "/bin/kanata")
                   "--cfg" #$(kanata-config r))
             #:log-file (string-append (or (getenv "XDG_STATE_HOME")
                                           (string-append (getenv "HOME") "/.local/state"))
                                       "/" #$(symbol->string (remap-service-name r)) ".log")))
   (stop #~(make-kill-destructor))))

(define (all-remaps d extra)
  (let ((seen '()))
    (for-each
     (lambda (r)
       (let* ((key (checked-name (remap-name r))) (old (assoc-ref seen key)))
         (cond ((not old) (set! seen (acons key r seen)))
               ((not (equal? old r)) (error "conflicting remap definitions" key)))))
     (append extra (if d (append-map mode-remaps (desktop-modes d)) '())))
    (map cdr (reverse seen))))

(define (action key effect)
  ;; The runtime needs only data, so it never loads Guix or the user's modules.
  (match effect
    (((? string? enter) (? string? leave))  ; original two-command protocol
     (list key #f enter leave #f))
    ((? mode-effect?)
     (let ((commands (list (effect-check effect) (effect-enter effect) (effect-leave effect))))
       (unless (every (lambda (s) (and (string? s) (not (string-null? s)))) commands)
         (error "expected nonempty check, enter and leave commands" key))
       (append (list key) commands (list (effect-session-local? effect)))))
    (_ (error "invalid mode effect" key effect))))

(define (trait-actions d trait)
  (let ((actions
         (filter-map
          (lambda (c)
            (let ((effect (component-trait c trait d)))
              (and effect
                   (action (string-append (checked-name trait) "/"
                                          (checked-name (component-name c)))
                           effect))))
          (desktop-primaries d))))
    (when (null? actions)
      (throw 'unsupported-mode-trait trait))
    actions))

(define (remap-action r)
  (let ((service (symbol->string (remap-service-name r)))
        (device (shell-word (remap-device r))))
    (action
     (string-append "remap/" (checked-name (remap-name r)))
     (mode-effect
      (check (string-append "state=$(herd remap-state " service ") || exit 2\n"
                            "case \"$state\" in active) exit 0;; inactive) exit 1;; *) exit 2;; esac"))
      ;; Shepherd can report a PID before Kanata has opened the device.
      ;; Reject an absent input before spawning a process that will exit.
      (enter (string-append "device=" device "\n"
                            "if ! test -c \"$device\" || ! test -r \"$device\"; then\n"
                            "  echo \"Cannot read input device $device\" >&2; exit 1\n"
                            "fi\nherd start " service))
      (leave (string-append "herd stop " service))))))

(define (resolve-plan p d)
  "Resolve P's traits into ordered, independently observable effects."
  (let* ((actions (append (append-map (lambda (t) (trait-actions d t)) (mode-traits p))
                          (append-map (lambda (t)
                                        (catch 'unsupported-mode-trait
                                          (lambda () (trait-actions d t))
                                          (lambda _ '())))
                                      (optional-traits p))
                          (map remap-action (mode-remaps p))))
         (keys (map car actions)))
    (unless (= (length keys) (length (delete-duplicates keys)))
      (error "duplicate mode effect" (mode-name p) keys))
    (cons (checked-name (mode-name p)) actions)))

(define (mode-resolution p d)
  "Return (NAME . ACTIONS) or (NAME . UNSUPPORTED-TRAIT) in this session."
  (catch 'unsupported-mode-trait
    (lambda () (resolve-plan p d))
    (lambda (_ trait) (cons (checked-name (mode-name p)) trait))))

(define (mode-plan p d)
  (let ((plan (mode-resolution p d)))
    (unless (list? (cdr plan))
      (error "no primary component implements mode trait" (cdr plan)))
    plan))

(define (checked-plans d resolve)
  (let* ((plans (cons '("default") (map (lambda (p) (resolve p d))
                                        (desktop-modes d))))
         (names (map car plans)))
    (unless (= (length names) (length (delete-duplicates names)))
      (error "duplicate or reserved mode name" names))
    plans))

(define (mode-plans d) (checked-plans d mode-plan))

(define (session-mode-plans d)
  "Resolve separately for each advertised session, including native roles."
  (let* ((sessions (desktop-compositors d))
         (tables (if (null? sessions)
                     (list (cons #f (mode-plans d)))
                     (map (lambda (s)
                            (cons (string-downcase (component-xdg-name s))
                                  (checked-plans (desktop-for-session d s) mode-resolution)))
                          sessions))))
    (unless (= (length tables) (length (delete-duplicates (map car tables))))
      (error "ambiguous XDG desktop names" (map car tables)))
    (for-each
     (lambda (plan)
       (unless (any (lambda (t) (list? (assoc-ref (cdr t) (car plan)))) tables)
         (error "mode unavailable in every session" (car plan) (cdr plan))))
     (cdar tables))
    tables))

(define (switch-program plans)
  (program-file "dots-mode"
    (with-imported-modules '((dots desktop mode runtime))
      #~(begin
          (use-modules (dots desktop mode runtime))
          (exit (run-session-modes '#$plans (cdr (command-line))))))))

(define (mode-commands d)
  (define choices
    (map car (filter list? (cdr (checked-plans d mode-resolution)))))
  (if (null? choices) '()
      (list (command #:name 'enable-mode #:description "Enable a mode alongside existing modes."
                    #:argument 'mode #:choices choices #:command "dots-mode enable")
            (command #:name 'disable-mode #:description "Release one mode's effects."
                    #:argument 'mode #:choices choices #:command "dots-mode disable"))))

(define (remap-commands d extra)
  "All declared remaps can be requested separately, including those in modes."
  (define choices (map (compose checked-name remap-name) (all-remaps d extra)))
  (define shared? (and d (pair? (desktop-modes d))))
  (define (request name doc action direct)
    (command #:name name #:description doc #:argument 'remap #:choices choices
             #:scope (if shared? 'session 'home)
             #:prefix (if shared? "remap/" "remap-")
             #:command (if shared? action direct)))
  (if (null? choices) '()
      (list (request 'start-remap "Request a key remap." "dots-mode enable" "herd start")
            (request 'stop-remap "Release a key remap." "dots-mode disable" "herd stop"))))

(define* (mode-services d #:optional (extra '()))
  "Home installs the switcher. Shepherd owns the independent remap processes."
  (let ((remaps (all-remaps d extra)))
    (append
     (if (and d (pair? (desktop-modes d)))
         ;; A direct request and a mode share the same checked effect and lock.
         ;; Slash cannot occur in a mode name, so these keys cannot collide.
         (let* ((manual (map (lambda (r)
                               (let ((a (remap-action r))) (list (car a) a)))
                             remaps))
                (program (switch-program
                          (map (lambda (table) (append table manual))
                               (session-mode-plans d)))))
           (list (simple-service 'dots-modes home-files-service-type
                                 (list (list ".local/bin/dots-mode" program)))))
         '())
     (if (null? remaps) '()
         (list (simple-service 'dots-remaps home-shepherd-service-type
                               (map remap-shepherd-service remaps)))))))

(define* (mode-udev-rules d #:optional (extra '()))
  (let ((remaps (all-remaps d extra)))
    (if (null? remaps)
        '()
        (cons "KERNEL==\"uinput\", SUBSYSTEM==\"misc\", OPTIONS+=\"static_node=uinput\", TAG+=\"uaccess\"\n"
              (map (lambda (r)
                     (format #f "SUBSYSTEM==\"input\", ATTRS{idVendor}==\"~a\", ATTRS{idProduct}==\"~a\", TAG+=\"uaccess\"\n"
                             (remap-vendor r) (remap-product r)))
                   remaps)))))
