;;; An intent describes a request. Evaluating it never runs the command.
(define-module (dots component intent)
  #:use-module (ice-9 regex)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:export (http-check intent intent? intent-name intent-description intent-command
            intent-requires intent-file? intent-unavailable intent-native?
            intent-argument intent-choices intent-prefix intent-scope))

(define-record-type <intent>
  (%intent name description command requires file? unavailable native? argument choices prefix scope)
  intent?
  (name intent-name)
  (description intent-description)
  (command intent-command)
  (requires intent-requires)
  (file? intent-file?)
  (unavailable intent-unavailable)
  (native? intent-native?)
  (argument intent-argument)
  (choices intent-choices)
  (prefix intent-prefix)
  (scope intent-scope))

(define* (intent #:key name description command (requires '()) (file? #f) unavailable (native? #f)
                 argument (choices '()) (prefix "") (scope 'session))
  "Declare a named operation. COMMAND is trusted site code. FILE? permits one
optional path passed as a separate argument. Give UNAVAILABLE instead of a
command when a provider cannot implement this request in the selected session.
NATIVE? describes a built-in operation with no external invocation.
ARGUMENT names a required selection from CHOICES. PREFIX maps a choice to
its program argument. SCOPE home makes an action independent of the session."
  (define (text? x) (and (string? x) (not (string-null? (string-trim-both x)))
                         (not (string-index x #\nul))))
  (unless (and (memq scope '(home session)) (string? prefix)
               (not (string-index prefix #\nul))
               (if argument
                   (and (symbol? argument) (not (eq? argument 'file))
                        (not file?) (not native?) (list? choices) (pair? choices)
                        (every text? choices)
                        (= (length choices) (length (delete-duplicates choices))))
                   (and (null? choices) (string-null? prefix)))
               (boolean? native?) (or (not native?) (and (not command) (not unavailable)))
               (symbol? name) (string-match "^[a-z][a-z0-9-]*$" (symbol->string name))
               (text? description) (boolean? file?) (list? requires) (every text? requires)
               (or native? (and (text? command) (not unavailable))
                   (and (not command) (text? unavailable))))
    (error "invalid intent" name))
  (%intent name description command requires file?
           (if native? "Built into the session. No external command is exposed." unavailable)
           native? (if file? 'file argument) choices prefix scope))

(define* (http-check #:key name description listener path)
  "Check a local HTTP endpoint without consulting proxy or curl configuration."
  (let ((host (car listener)) (port (cadr listener)))
    (unless (and (string? host) (false-if-exception (inet-pton AF_INET host))
                 (exact-integer? port) (<= 1 port 65535)
                 (string-match "^/[a-zA-Z0-9./_-]*$" path))
      (error "invalid HTTP check" listener path))
    (intent #:name name #:description description #:requires '("curl")
            #:command (format #f "curl -q --noproxy '*' -fsS --max-time 5 http://~a:~a~a"
                              (if (string=? host "0.0.0.0") "127.0.0.1" host)
                              port path))))
