(define-module (dots mcp 3dpipeline)
  #:use-module (guix gexp)
  #:use-module (dots config toml)
  #:export (3dpipeline-approved-tools
            3dpipeline-claude-server
            3dpipeline-claude-settings
            3dpipeline-codex-config))

(define 3dpipeline-approved-tools
  '("capabilities" "jobs" "job_status" "job_result" "artifacts" "audit" "review_images"
    "validate" "prepare" "verify_model" "check_gpu" "reconstruct" "review" "register_view"
    "texture" "lowpoly" "rig" "report"))

(define (launcher checkout) (string-append checkout "/bin/3dpipeline-mcp"))

(define (json-strings items)
  (string-join (map (lambda (s) (string-append "\"" s "\"")) items) ", "))

(define (3dpipeline-claude-server checkout state)
  (string-append "\"3dpipeline\": {\"command\": \"" (launcher checkout)
                 "\", \"env\": {\"PIPELINE3D_STATE\": \"" state "\"}}"))

(define (3dpipeline-claude-settings state)
  (plain-file "settings.json"
              (string-append
               "{\"permissions\": {\"allow\": ["
               (json-strings
                (append (map (lambda (tool) (string-append "mcp__3dpipeline__" tool))
                             3dpipeline-approved-tools)
                        (list (string-append "Read(/" state "/**)"))))
               "]}}\n")))

(define (3dpipeline-codex-config checkout state)
  (plain-file "config.toml"
              (string-append
               (toml
                (append
                 `(("mcp_servers.3dpipeline"
                    (command . ,(launcher checkout))
                    (startup_timeout_sec . 300)
                    (tool_timeout_sec . 120))
                   ("mcp_servers.3dpipeline.env"
                    (PIPELINE3D_STATE . ,state)))
                 (map (lambda (tool)
                        `(,(string-append "mcp_servers.3dpipeline.tools." tool)
                          (approval_mode . "approve")))
                      3dpipeline-approved-tools)))
               "\n")))
