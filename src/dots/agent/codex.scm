(define-module (dots agent codex)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (guix gexp)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:use-module (dots config toml)
  #:use-module (dots agent base)
  #:export (<codex> codex))

(define-class <codex> (<agent>))
(define codex (make <codex> #:name 'codex))

(define-method (component-packages (c <codex>)) '())

(define (server-tables s)
  (let ((table (string-append "mcp_servers." (mcp-server-name s))))
    (append
     `((,table
        (command . ,(mcp-server-command s))
        ,@(if (null? (mcp-server-args s))
              '()
              `((args . ,(list->vector (mcp-server-args s)))))
        ,@(if (mcp-server-startup-timeout s)
              `((startup_timeout_sec . ,(mcp-server-startup-timeout s)))
              '())
        ,@(if (mcp-server-tool-timeout s)
              `((tool_timeout_sec . ,(mcp-server-tool-timeout s)))
              '())))
     (if (null? (mcp-server-env s))
         '()
         `((,(string-append table ".env") ,@(mcp-server-env s))))
     (map (lambda (tool)
            `(,(string-append table ".tools." tool) (approval_mode . "approve")))
          (mcp-server-approved s)))))

(define-method (component-etc-files (c <codex>) desktop)
  (let ((servers (desktop-mcp-servers desktop)))
    (if (null? servers)
        '()
        `(("codex/config.toml"
           ,(apply mixed-text-file "config.toml"
                   (append (toml-text (append-map server-tables servers))
                           '("\n"))))))))

(define-method (component-home-files (c <codex>) desktop)
  (append (skill-files ".agents/skills" desktop)
          (instructions-files ".codex/AGENTS.md" desktop)))
