(use-modules (dots))

(define maintainer
  (user #:name "maintainer" #:agents (list codex) #:agent-tools (site-tools)))
(define writer
  (user #:name "writer" #:agents (list codex)
        #:models (list (model (name "local") (file "/home/writer/local.gguf")))))

(site #:machines (list (machine #:host "demo" #:users (list maintainer writer))))
