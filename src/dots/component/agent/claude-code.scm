(define-module (dots component agent claude-code)
  #:use-module (oop goops)
  #:use-module (guix gexp)
  #:use-module (srfi srfi-1)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module (dots config json)
  #:use-module (dots component agent base)
  #:use-module (dots desktop theme base)
  #:use-module ((dots packages devel claude-code) #:prefix pkg:)
  #:export (<claude-code> claude-code))

(define-component claude-code <agent> #:name 'claude
  (description (c) "Claude Code reads servers from ~/.config/claude-code/mcp.json and skills from ~/.claude/skills.")
  (packages (c) (list pkg:claude-code))
  (usage (c desktop)
    #~(lambda (days)
        (let ((since (iso-since days)) (seen (make-hash-table)) (sessions (make-hash-table))
              (input 0) (output 0) (models '()))
          (for-each
           (lambda (file)
             (for-each
              (match-lambda
                ((id session at in out model)
                 (when (and (string>=? at since) (not (hash-ref seen id)))
                   (hash-set! seen id #t)
                   (hash-set! sessions session #t)
                   (set! input (+ input in))
                   (set! output (+ output out))
                   (when (and model (not (string-prefix? "<" model)) (not (member model models)))
                     (set! models (cons model models))))))
              (json-lines file "\"usage\":{\"input_tokens\""
                (lambda (e)
                  (let ((id (ref e "message" "id")) (u (ref e "message" "usage")))
                    (and id u
                         (list id (ref e "sessionId") (or (ref e "timestamp") "")
                               (+ (or (ref u "input_tokens") 0)
                                  (or (ref u "cache_creation_input_tokens") 0)
                                  (or (ref u "cache_read_input_tokens") 0))
                               (or (ref u "output_tokens") 0)
                               (ref e "message" "model"))))))))
           (files-since (home-path ".claude/projects") ".jsonl" days))
          `((sessions . ,(hash-count (const #t) sessions)) (input . ,input)
            (output . ,output) (models . ,models) (limit . #f)))))
  (config-files (c desktop)
    (let ((servers (agent-servers c desktop)))
      (append
       (if (null? servers)
           '()
           `(("claude-code/mcp.json"
              ,(json-file "mcp.json"
                          (json-text `((mcpServers . ,(map server-entry servers))))))))
       (let ((allow (append-map allowed servers))
             (theme (and (desktop? desktop) (desktop-theme desktop))))
         `(("claude-code/settings.json"
            ,(json-file "settings.json"
                        (json-text
                         `(,@(if theme
                                 `((theme . ,(if (dark-color? (theme-color-or theme 'console 'bg))
                                                 "dark" "light")))
                                 '())
                           ,@(if (null? allow)
                                 '()
                                 `((permissions (allow . ,(list->vector allow))))))))))))))
  (home-files (c desktop)
    (append (skill-files ".claude/skills" (agent-skills c desktop))
            (instructions-files ".claude/CLAUDE.md" (agent-instructions c desktop)))))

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

;; This adapter generates no model-provider settings.
(define-method (agent-models (a <claude-code>) d)
  (when (pair? (agent-model-names a))
    (error "Claude Code does not accept local model providers" (agent-model-names a)))
  '())
