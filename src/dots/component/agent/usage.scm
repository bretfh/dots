(define-module (dots component agent usage)
  #:use-module (srfi srfi-1)
  #:use-module (guix gexp)
  #:use-module ((gnu packages guile) #:select (guile-json-4))
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module ((dots build resolution) #:select (with-resolution))
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module (dots site services crash)
  #:export (agent-tool-services))

(define (session-value d value)
  "Compile the session choices into the installed program. Resolve the
display here at invocation, since Home is shared by all of its logins."
  (let ((choices (map (lambda (s)
                        (cons (string-downcase (component-xdg-name s))
                              (value (desktop-for-session d s))))
                      (desktop-compositors d))))
    #~(let ((ids (string-split (string-downcase (or (getenv "XDG_CURRENT_DESKTOP") "")) #\:)))
        (let loop ((rest '#$choices))
          (cond ((null? rest) #$(value d))
                ((member (caar rest) ids) (cdar rest))
                (else (loop (cdr rest))))))))

(define (usage-entries d)
  (filter-map
   (lambda (a)
     (define (launch view)
       (and=> (desktop-terminal-exec view)
              (lambda (exec) (string-append exec " " (component-launch a)))))
     (let ((reader (component-usage a d)))
       (and reader
            #~(list #$(symbol->string (component-name a))
                    #$(session-value d (lambda (view) (eq? a (desktop-agent view))))
                    #$(session-value d launch)
                    #$reader))))
   (desktop-agents d)))

(define (agents-program d)
  (program-file
   "dots-agents"
   (with-extensions (list guile-json-4)
     (with-imported-modules '((dots component agent logs))
       #~(begin
           (use-modules (dots component agent logs) (ice-9 format) (ice-9 match) (srfi srfi-1))
           (define days
             (match (command-line)
               ((_ n) (string->number n))
               (_ 7)))
           (define results
             (map (match-lambda
                    ((name default? command reader) (list name default? command (reader days))))
                  (list #$@(usage-entries d))))
           (prune-json-cache 30)
           (define (tokens n)
             (cond ((>= n 1000000) (format #f "~,1fM" (/ n 1000000.)))
                   ((>= n 1000) (format #f "~,1fk" (/ n 1000.)))
                   (else (number->string n))))
           (define (limit-text l)
             (if l
                 (format #f "~a% of ~ad, resets ~a"
                         (assoc-ref l 'used)
                         (round (/ (or (assoc-ref l 'window-minutes) 0) 1440))
                         (strftime "%a %H:%M" (localtime (or (assoc-ref l 'resets-at) 0))))
                 ""))
           (format #t "last ~a days~%" days)
           (for-each
            (match-lambda
              ((name default? command r)
               (format #t "~a~10a ~4d sessions  in ~8a out ~8a ~a ~a~%"
                       (if default? "*" " ") name
                       (assoc-ref r 'sessions)
                       (tokens (assoc-ref r 'input)) (tokens (assoc-ref r 'output))
                       (string-join (assoc-ref r 'models) ",")
                       (limit-text (assoc-ref r 'limit)))))
            results)
           (let* ((dir (string-append (or (getenv "XDG_STATE_HOME")
                                          (home-path ".local/state"))
                                      "/dots"))
                  (file (string-append dir "/agents.lisp")))
             (unless (file-exists? dir) (mkdir dir))
             (call-with-output-file file
               (lambda (port)
                 (format port "(~{~a~^~% ~})~%"
                         (map (match-lambda
                                ((name default? command r)
                                 (let ((l (assoc-ref r 'limit)))
                                   (format #f "(:agent ~s :default ~a :command ~a :days ~a :sessions ~a :input ~a :output ~a :models (~{~s~^ ~})~@[ :limit ~a~])"
                                           name (if default? "t" "nil") (if command (format #f "~s" command) "nil") days
                                           (assoc-ref r 'sessions) (assoc-ref r 'input)
                                           (assoc-ref r 'output) (assoc-ref r 'models)
                                           (and l (format #f "(:used ~a :window-minutes ~a :resets-at ~a)"
                                                          (assoc-ref l 'used)
                                                          (assoc-ref l 'window-minutes)
                                                          (assoc-ref l 'resets-at)))))))
                              results))))))))))

(define (agent-tool-services d)
  ;; A method may construct the selected agent. Collect the clients and
  ;; compile their login choices in the same evaluation, even at the REPL.
  (with-resolution
    (if (null? (desktop-agents d))
        '()
        (list (simple-service 'dots-agent-tools home-files-service-type
                              `((".local/bin/dots-agents" ,(agents-program d))
                                ,@(let ((ask (and (any (lambda (s)
                                                          (desktop-ask-command (desktop-for-session d s)))
                                                        (desktop-compositors d))
                                                   (session-value d desktop-ask-command))))
                                    (if ask
                                        `((".local/bin/dots-crash" ,(crash-program ask)))
                                        '()))))))))
