(define-module (dots agent claude-code)
  #:use-module (oop goops)
  #:use-module (srfi srfi-1)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:use-module (dots config json)
  #:use-module (dots agent base)
  #:use-module (dots theme base)
  #:use-module ((dots packages claude-code) #:prefix pkg:)
  #:export (<claude-code> claude-code))

(define-class <claude-code> (<agent>))
(define claude-code (make <claude-code> #:name 'claude))

(define-method (component-packages (c <claude-code>)) (list pkg:claude-code))

(define (server-entry s)
  (cons (mcp-server-name s)
        (append `((command . ,(mcp-server-command s)))
                (if (null? (mcp-server-args s))
                    '()
                    `((args . ,(list->vector (mcp-server-args s)))))
                (if (null? (mcp-server-env s))
                    '()
                    `((env . ,(mcp-server-env s)))))))

(define (allowed s)
  (append (map (lambda (tool) (string-append "mcp__" (mcp-server-name s) "__" tool))
               (mcp-server-approved s))
          (map (lambda (path) (string-append "Read(/" path "/**)"))
               (mcp-server-readable s))))

(define-method (component-config-files (c <claude-code>) desktop)
  (let ((servers (desktop-mcp-servers desktop)))
    (append
     (if (null? servers)
         '()
         `(("claude-code/mcp.json"
            ,(json-file "mcp.json"
                        (json-text `((mcpServers . ,(map server-entry servers))))))))
     (let ((allow (append-map allowed servers))
           (theme (desktop-theme desktop)))
       `(("claude-code/settings.json"
          ,(json-file "settings.json"
                      (json-text
                       `((theme . ,(if (dark-color? (theme-color-or theme 'console 'bg))
                                       "dark"
                                       "light"))
                         ,@(if (null? allow)
                               '()
                               `((permissions (allow . ,(list->vector allow))))))))))))))

(define-method (component-home-files (c <claude-code>) desktop)
  (append (skill-files ".claude/skills" desktop)
          (instructions-files ".claude/CLAUDE.md" desktop)))
