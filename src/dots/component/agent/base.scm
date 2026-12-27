(define-module (dots component agent base)
  #:use-module (oop goops)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 regex)
  #:export (mcp-server mcp-server?
            mcp-server-name mcp-server-command mcp-server-args mcp-server-env
            mcp-server-approved mcp-server-readable
            mcp-server-startup-timeout mcp-server-tool-timeout
            skill skill? skill-name skill-directory
            validate-resources skill-import skill-files instructions-files json-file))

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

(define (validate-resources kind items name)
  "Check that names are unambiguous in client settings and file paths."
  (let ((names (map name items)))
    (for-each (lambda (n)
                (unless (and (string? n) (string-match "^[a-zA-Z0-9_-]+$" n))
                  (error "invalid resource name" kind n))) names)
    (unless (= (length names) (length (delete-duplicates names)))
      (error "duplicate resource" kind names))))

(define-method (skill-import client name)
  "Return the client's instruction to include a skill at startup, if supported."
  #f)

(define (skill-files dir skills)
  (map (lambda (s)
         (list (string-append dir "/" (skill-name s)) (skill-directory s)))
       skills))

(define (instructions-files path file)
  (if file (list (list path file)) '()))

(define %json-files (make-hash-table))

(define (json-file name pieces)
  (let ((key (cons name pieces)))
    (or (hash-ref %json-files key)
        (let ((file (apply mixed-text-file name (append pieces '("\n")))))
          (hash-set! %json-files key file)
          file))))
