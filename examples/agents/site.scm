(use-modules (dots))

(define guest
  (user #:name "guest" #:desktop default-desktop
        #:agents (list (agent claude-code #:servers '("dots") #:skills '("dots"))
                       (agent qwen-code #:servers '() #:skills '() #:models '("small")))
        #:agent-tools (site-tools)
        #:models (list (model (name "small") (file "/home/guest/models/small.gguf")
                              (description "Local GGUF model")))))

(site #:machines (list (machine #:host "demo" #:users (list guest))))
