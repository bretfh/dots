(define-module (dots desktop profile base)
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
  #:use-module (dots component intent)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots desktop)
  #:use-module (ice-9 regex)
  #:export (mode mode? mode-name mode-effect mode-commands remap-commands
            profile profile? profile-name profile-traits optional-traits profile-remaps
            remap remap? remap-name remap-vendor remap-product remap-device remap-keys
            profile-effect profile-effect? profile-plan profile-plans profile-resolution session-profile-plans
            profile-services profile-udev-rules profile-command))

(define-record-type* <profile> profile make-profile
  profile?
  (name   profile-name)
  (optional-traits optional-traits (default '()))
  (traits profile-traits (default '()))
  (remaps profile-remaps (default '())))

;; A probe exits 0 when the effect holds, 1 when absent, and >1 on error.
;; Session-local processes are started by the new compositor on login.
(define-record-type* <profile-effect> profile-effect make-profile-effect
  profile-effect?
  (check effect-check)
  (enter effect-enter)
  (leave effect-leave)
  (session-local? effect-session-local? (default #f)))

(define-syntax-rule (mode field ...) (profile field ...))
(define-syntax-rule (mode-effect field ...) (profile-effect field ...))
(define mode? profile?)
(define mode-name profile-name)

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
      (error "invalid profile or effect name" name))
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
           (name 'profile-state)
           (documentation "Print the current remap state for dots-profile.")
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
     (append extra (if d (append-map profile-remaps (desktop-profiles d)) '())))
    (map cdr (reverse seen))))

(define (action key effect)
  ;; The runtime needs only data, so it never loads Guix or the user's modules.
  (match effect
    (((? string? enter) (? string? leave))  ; original two-command protocol
     (list key #f enter leave #f))
    ((? profile-effect?)
     (let ((commands (list (effect-check effect) (effect-enter effect) (effect-leave effect))))
       (unless (every (lambda (s) (and (string? s) (not (string-null? s)))) commands)
         (error "expected nonempty check, enter and leave commands" key))
       (append (list key) commands (list (effect-session-local? effect)))))
    (_ (error "invalid profile effect" key effect))))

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
      (throw 'unsupported-profile-trait trait))
    actions))

(define (remap-action r)
  (let ((service (symbol->string (remap-service-name r)))
        (device (shell-word (remap-device r))))
    (action
     (string-append "remap/" (checked-name (remap-name r)))
     (profile-effect
      (check (string-append "state=$(herd profile-state " service ") || exit 2\n"
                            "case \"$state\" in active) exit 0;; inactive) exit 1;; *) exit 2;; esac"))
      ;; Shepherd can report a PID before Kanata has opened the device.
      ;; Reject an absent input before spawning a process that will exit.
      (enter (string-append "device=" device "\n"
                            "if ! test -c \"$device\" || ! test -r \"$device\"; then\n"
                            "  echo \"Cannot read input device $device\" >&2; exit 1\n"
                            "fi\nherd start " service))
      (leave (string-append "herd stop " service))))))

(define (resolve-plan p d)
  "Resolve P's intent into ordered, independently observable effects."
  (let* ((actions (append (append-map (lambda (t) (trait-actions d t)) (profile-traits p))
                          (append-map (lambda (t)
                                        (catch 'unsupported-profile-trait
                                          (lambda () (trait-actions d t))
                                          (lambda _ '())))
                                      (optional-traits p))
                          (map remap-action (profile-remaps p))))
         (keys (map car actions)))
    (unless (= (length keys) (length (delete-duplicates keys)))
      (error "duplicate profile effect" (profile-name p) keys))
    (cons (checked-name (profile-name p)) actions)))

(define (profile-resolution p d)
  "Return (NAME . ACTIONS) or (NAME . UNSUPPORTED-TRAIT) in this session."
  (catch 'unsupported-profile-trait
    (lambda () (resolve-plan p d))
    (lambda (_ trait) (cons (checked-name (profile-name p)) trait))))

(define (profile-plan p d)
  (let ((plan (profile-resolution p d)))
    (unless (list? (cdr plan))
      (error "no primary component implements profile trait" (cdr plan)))
    plan))

(define (checked-plans d resolve)
  (let* ((plans (cons '("default") (map (lambda (p) (resolve p d))
                                        (desktop-profiles d))))
         (names (map car plans)))
    (unless (= (length names) (length (delete-duplicates names)))
      (error "duplicate or reserved profile name" names))
    plans))

(define (profile-command d)
  "Offer exactly the profiles supported in this session, plus default."
  (and (pair? (desktop-profiles d))
       (intent #:name 'switch-profile #:description "Switch the current session profile."
               #:command "dots-profile" #:argument 'profile
               #:choices (map car (filter list? (checked-plans d profile-resolution))))))

(define (profile-plans d) (checked-plans d profile-plan))

(define (session-profile-plans d)
  "Resolve separately for each advertised session, including native roles."
  (let* ((sessions (desktop-compositors d))
         (tables (if (null? sessions)
                     (list (cons #f (profile-plans d)))
                     (map (lambda (s)
                            (cons (string-downcase (component-xdg-name s))
                                  (checked-plans (desktop-for-session d s) profile-resolution)))
                          sessions))))
    (unless (= (length tables) (length (delete-duplicates (map car tables))))
      (error "ambiguous XDG desktop names" (map car tables)))
    (for-each
     (lambda (plan)
       (unless (any (lambda (t) (list? (assoc-ref (cdr t) (car plan)))) tables)
         (error "profile unavailable in every session" (car plan) (cdr plan))))
     (cdar tables))
    tables))

(define (switch-program plans)
  (program-file "dots-profile"
    (with-imported-modules '((dots desktop profile runtime))
      #~(begin
          (use-modules (dots desktop profile runtime))
          (exit (run-session-profiles '#$plans (cdr (command-line))))))))

(define (mode-commands d)
  (define choices
    (map car (filter list? (cdr (checked-plans d profile-resolution)))))
  (if (null? choices) '()
      (list (intent #:name 'enable-mode #:description "Enable a mode alongside existing modes."
                    #:argument 'mode #:choices choices #:command "dots-mode enable")
            (intent #:name 'disable-mode #:description "Release one mode's effects."
                    #:argument 'mode #:choices choices #:command "dots-mode disable"))))

(define (remap-commands extra)
  (define choices (map (compose checked-name remap-name) extra))
  (if (null? choices) '()
      (list (intent #:name 'start-remap #:description "Start a Shepherd remap service."
                    #:argument 'remap #:choices choices #:prefix "remap-" #:command "herd start")
            (intent #:name 'stop-remap #:description "Stop a Shepherd remap service."
                    #:argument 'remap #:choices choices #:prefix "remap-" #:command "herd stop"))))

(define* (profile-services d #:optional (extra '()))
  "Home installs the switcher. Shepherd owns the independent remap processes."
  (let ((remaps (all-remaps d extra)))
    (append
     (if (and d (pair? (desktop-profiles d)))
         (let ((program (switch-program (session-profile-plans d))))
           (list (simple-service 'dots-profiles home-files-service-type
                                 (list (list ".local/bin/dots-mode" program)
                                       (list ".local/bin/dots-profile" program)))))
         '())
     (if (null? remaps) '()
         (list (simple-service 'dots-remaps home-shepherd-service-type
                               (map remap-shepherd-service remaps)))))))

(define* (profile-udev-rules d #:optional (extra '()))
  (let ((remaps (all-remaps d extra)))
    (if (null? remaps)
        '()
        (cons "KERNEL==\"uinput\", SUBSYSTEM==\"misc\", OPTIONS+=\"static_node=uinput\", TAG+=\"uaccess\"\n"
              (map (lambda (r)
                     (format #f "SUBSYSTEM==\"input\", ATTRS{idVendor}==\"~a\", ATTRS{idProduct}==\"~a\", TAG+=\"uaccess\"\n"
                             (remap-vendor r) (remap-product r)))
                   remaps)))))
