(define-module (dots component application claude-acp)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots component agent base)
  #:use-module (dots packages devel claude-agent-acp)
  #:export (claude-acp))

(define-component claude-acp <application>
  (description (c) "Provides the adapter for editors that use the Agent Client Protocol.")
  (launch (c) "claude-agent-acp")
  (packages (c) (list claude-agent-acp)))
