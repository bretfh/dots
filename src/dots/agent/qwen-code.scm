(define-module (dots agent qwen-code)
  #:use-module (oop goops)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:use-module (dots config json)
  #:use-module (dots agent base)
  #:use-module ((dots packages qwen-code) #:prefix pkg:)
  #:export (<qwen-code> qwen-code))

(define-class <qwen-code> (<agent>))
(define qwen-code (make <qwen-code> #:name 'qwen))

(define-method (component-packages (c <qwen-code>)) (list pkg:qwen-code))

(define (server-entry s)
  (cons (mcp-server-name s)
        (append `((command . ,(mcp-server-command s)))
                (if (null? (mcp-server-args s))
                    '()
                    `((args . ,(list->vector (mcp-server-args s)))))
                (if (null? (mcp-server-env s))
                    '()
                    `((env . ,(mcp-server-env s))))
                (if (mcp-server-tool-timeout s)
                    `((timeout . ,(* 1000 (mcp-server-tool-timeout s))))
                    '()))))

(define-method (component-config-files (c <qwen-code>) desktop)
  (let ((servers (desktop-mcp-servers desktop)))
    (if (null? servers)
        '()
        `(("qwen-code/settings.json"
           ,(json-file "settings.json"
                       (json-text `((mcpServers . ,(map server-entry servers))))))))))

(define-method (component-home-files (c <qwen-code>) desktop)
  (append (skill-files ".qwen/skills" desktop)
          (instructions-files ".qwen/QWEN.md" desktop)))
