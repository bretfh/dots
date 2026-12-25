;;; Public agent contracts on stock Guix. No provider credentials or network.
(use-modules (dots) (dots desktop) (dots tools methods)
             (dots tools inspect) (dots tools commands)
             (dots component agent claude-code) (dots component agent codex)
             (dots component agent qwen-code) (gnu home) (gnu system)
             (srfi srfi-1) (srfi srfi-64))
(test-begin "agents")

(define (server id) (mcp-server (name id) (command "hello")))
(define (worker name agent)
  (user #:name name #:agents (list agent) #:mcp-servers (list (server name))))
(define (inventory . users)
  (site #:machines (list (machine #:host "demo" #:class <guest> #:users users))))
(define left (worker "left" codex))
(define right (worker "right" codex))
(define pair (inventory left right))
(for-each
 (lambda (agent)
   (let* ((u (worker "demo" agent)) (site (inventory u)))
     (test-assert (symbol->string (component-name agent))
       (home-environment? (select-home site #:host "demo" #:user "demo")))
     (test-assert "reference includes user server"
       (string-contains (reference-markdown (site-machines site)) "MCP servers: demo"))))
 (list claude-code qwen-code codex))
(test-assert "distinct Codex homes share a system"
  (operating-system? (select-system pair #:host "demo")))
(let ((d (user-components left (select-machine pair #:host "demo"))))
  (test-assert "Codex config belongs to Home"
    (and (assoc ".codex/config.toml" (desktop-home-files d)) (null? (desktop-etc-files d)))))
(test-error "different machine-wide Codex configs conflict" #t
  (select-system (inventory (worker "left" system-codex) (worker "right" system-codex))
                 #:host "demo"))
(test-error "duplicate server" #t
  (user #:name "demo" #:mcp-servers (list (server "a") (server "a"))))
(test-error "model listener conflict" #t
  (user #:name "demo" #:models (list (model (name "one") (file "/one"))
                                    (model (name "two") (file "/two")))))
(test-error "invalid model port" #t
  (user #:name "demo" #:models (list (model (name "one") (file "/one") (port 65536)))))
(unsetenv "DOTS_HOSTNAME")
(unsetenv "DOTS_USER")
(test-assert "build and inspection select a singleton off host"
  (and (home-environment? (select-home (inventory left)))
       (eq? left (pick-user (select-machine (inventory left)) #f))))
(test-error "explicit login never falls back" #t (select-home (inventory left) #:user "other"))
(test-assert "headless composition is not a desktop"
  (not (desktop? (user-components left (select-machine pair)))))
(define-component editor-tools <editor>
  (servers (c) (list (server "editor-tools"))))
(test-equal "component resources also work outside the application list"
  1 (length (desktop-mcp-servers (desktop (inherit default-desktop) (editor editor-tools)))))
(define-desktop shared
  (inherit default-desktop)
  (session niri sway)
  (picker fuzzel wofi)
  (agent claude-code))
(define-desktop custom
  (inherit shared)
  (session-roles '((sway (picker . wofi)))))
(define owner
  (user #:name "guest" #:desktop custom #:agents (list qwen-code)
        #:mcp-servers (list (server "my-tools"))))
(define host (machine #:host "demo" #:users (list owner)))
(define index (explanation-index owner host))
(define (first-topic name)
  (vector-ref (assq-ref (explain-report index name) 'matches) 0))
(define (source name) (assq-ref (first-topic name) 'source))
(test-equal "agent can trace an individual server" #("claude" "qwen")
  (assq-ref (first-topic "my-tools") 'agents))
(test-equal "per-session override explains the selected choice" "custom"
  (assq-ref (source "Mod4+D") 'declaration))
(test-equal "base choice retains its source" "shared"
  (assq-ref (source "Mod+D") 'declaration))
(test-equal "merging user choices preserves original agent source" "shared"
  (assq-ref (source "agent") 'declaration))
(test-assert "added agent points to the site"
  (string-suffix? "agents.scm" (assq-ref (source "qwen") 'file)))
(test-equal "server and added agent have one source" (source "qwen") (source "my-tools"))
(define local (model (name "small") (file "/models/small.gguf")))
(define task
  (desktop (inherit custom)
    (session-roles '((sway (idler . #f))))
    (profiles (list (profile (name 'work) (traits '(awake)))))
    (models (list local))))
(define operator (user #:name "guest" #:desktop task))
(define snapshot (explanation-index operator (machine #:host "demo" #:users (list operator))))
(define (plan name value session) (command-plan snapshot name value session))
(test-equal "editor paths remain a single opaque value" "a file.org"
  (cdr (plan "open-editor" "a file.org" "niri")))
(test-equal "model operation resolves once, independent of the current session"
  "model-small" (cdr (plan "start-model" "small" #f)))
(test-equal "stop the same model" "model-small" (cdr (plan "stop-model" "small" "sway")))
(test-assert "unknown model refused" (string? (plan "start-model" "unknown" #f)))
(test-assert "profile needs a name" (string? (plan "switch-profile" #f "niri")))
(test-equal "supported profile" "work" (cdr (plan "switch-profile" "work" "niri")))
(test-assert "unsupported profile" (string? (plan "switch-profile" "work" "sway")))
(test-equal "leave a profile" "default" (cdr (plan "switch-profile" "default" "niri")))
(test-error "duplicate choices refused" #t
  (intent #:name 'demo #:description "Demo" #:command "hello" #:argument 'key
          #:choices '("same" "same")))
(define limited (agent qwen-code #:servers '() #:skills '() #:models '("small")))
(define managed
  (user #:name "guest" #:agents (list claude-code limited)
        #:agent-tools (site-tools #:root (getcwd)) #:models (list local)))
(define test-host (select-machine (inventory managed)))
(define result (user-components managed test-host))
(test-assert "tools do not create a graphical session" (not (desktop? result)))
(test-equal "assignment leaves the shared component intact"
  1 (length (agent-servers qwen-code result)))
(test-assert "excluded server, skill and instructions are absent"
  (and (null? (agent-servers limited result)) (null? (agent-skills limited result))
       (not (agent-instructions limited result))
       (not (assoc ".qwen/QWEN.md" (desktop-home-files result)))))
(test-assert "assigned skills and instructions installed"
  (and (assoc ".claude/skills/dots" (desktop-home-files result))
       (assoc ".claude/CLAUDE.md" (desktop-home-files result))))
(test-equal "Claude has no local provider" '() (agent-models claude-code result))
(test-equal "selected model reaches Qwen" (list local) (agent-models limited result))
(test-equal "explanation agrees with the configured client" #("qwen")
  (assq-ref (vector-ref (assq-ref (explain-report (explanation-index managed test-host) "small")
                                  'matches) 0) 'agents))
(test-error "duplicate requested resource" #t (agent codex #:servers '("srv" "srv")))
(test-error "unsupported provider" #t
  (agent-models (agent claude-code #:models '("small")) result))
(test-error "missing server fails at composition" #t
  (select-home (inventory (worker "guest" (agent codex #:servers '("missing"))))))
(test-error "tools without a client" #t
  (select-home (inventory (user #:name "guest" #:agent-tools (site-tools #:root (getcwd))))))
(test-equal "a local model is active once across sessions without a build context"
  1 (count (lambda (c) (eq? (component-name c) 'local-models)) (desktop-active task)))
(test-assert "the active provider is not an alternative"
  (not (memq 'local-models (map component-name (desktop-alternatives task)))))
(test-assert "inheriting without models also removes the service"
  (null? (desktop-model-components (desktop (inherit task) (models '())))))
(define failures (test-runner-fail-count (test-runner-current)))
(test-end "agents")
(exit (zero? failures))
