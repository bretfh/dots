;;; Non-graphical component contributions. No session, display or theme.
(define-module (dots home)
  #:use-module (dots component)
  #:use-module (dots component agent base)
  #:use-module (dots component agent models)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:use-module (oop goops)
  #:export (home-components home-components? home-applications home-agents
            home-models home-model-components home-servers home-skills
            home-server-inputs home-skill-inputs home-instructions
            home-assets home-sources home-members))

(define-record-type <home-components>
  (%home apps agents models providers servers skills inputs resources instructions assets sources)
  home-components?
  (apps home-applications) (agents home-agents)
  (models home-models) (providers home-model-components)
  (servers home-servers) (skills home-skills)
  (inputs home-server-inputs) (resources home-skill-inputs)
  (instructions home-instructions) (assets home-assets) (sources home-sources))

(define (home-members h)
  "All programs contributed by H, including non-default clients."
  (append (home-agents h) (home-applications h) (home-model-components h)))

(define* (home-components apps agents models servers skills sources #:key instructions assets)
  "Combine the non-graphical contributions of a login."
  (for-each
   (lambda (items class)
     (unless (and (every (lambda (c) (is-a? c class)) items)
                  (= (length items) (length (delete-duplicates (map component-name items)))))
       (error "expected distinct components" (class-name class))))
   (list apps agents) (list <application> <agent>))
  (validate-models models)
  (let* ((providers (model-components models))
         (members (append agents apps providers))
         (all-servers (append servers (append-map component-servers members)))
         (all-skills (append skills (append-map component-skills members))))
    (validate-resources 'server all-servers mcp-server-name)
    (validate-resources 'skill all-skills skill-name)
    (%home apps agents models providers all-servers all-skills servers skills
           instructions assets sources)))
