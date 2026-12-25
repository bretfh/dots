(define-module (dots component agent base)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (dots desktop)
  #:export (mcp-server mcp-server?
            mcp-server-name mcp-server-command mcp-server-args mcp-server-env
            mcp-server-approved mcp-server-readable
            mcp-server-startup-timeout mcp-server-tool-timeout
            skill skill? skill-name skill-directory
            skill-files instructions-files json-file))

(define-record-type* <mcp-server> mcp-server make-mcp-server
  mcp-server?
  (name            mcp-server-name)
  (command         mcp-server-command)
  (args            mcp-server-args            (default '()))
  (env             mcp-server-env             (default '()))
  (approved        mcp-server-approved        (default '()))
  (readable        mcp-server-readable        (default '()))
  (startup-timeout mcp-server-startup-timeout (default #f))
  (tool-timeout    mcp-server-tool-timeout    (default #f)))

(define-record-type* <skill> skill make-skill
  skill?
  (name      skill-name)
  (directory skill-directory))

(define (skill-files dir desktop)
  (map (lambda (s)
         (list (string-append dir "/" (skill-name s)) (skill-directory s)))
       (desktop-skills desktop)))

(define (instructions-files path desktop)
  (let ((file (desktop-instructions desktop)))
    (if file (list (list path file)) '())))

(define %json-files (make-hash-table))

(define (json-file name pieces)
  (let ((key (cons name pieces)))
    (or (hash-ref %json-files key)
        (let ((file (apply mixed-text-file name (append pieces '("\n")))))
          (hash-set! %json-files key file)
          file))))
