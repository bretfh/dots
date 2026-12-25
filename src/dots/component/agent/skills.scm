(define-module (dots component agent skills)
  #:use-module (guix gexp)
  #:use-module (dots tools deferred)
  #:use-module (dots tools methods)
  #:use-module (dots component agent base)
  #:export (dots-skill dots-instructions project-store-skill))

(define* (dots-skill machines #:key notes)
  (skill
   (name "dots")
   (directory
    (file-union "dots-skill"
                `(("SKILL.md" ,(local-file "../../../../skills/dots/SKILL.md"))
                  ("reference.md" ,(deferred-text-file
                                    "reference.md"
                                    (lambda () (reference-markdown machines))))
                  ,@(if notes `(("notes.md" ,notes)) '()))))))

(define project-store-skill
  (skill
   (name "project-store")
   (directory (local-file "../../../../skills/project-store" #:recursive? #t))))

(define* (dots-instructions root #:key framework)
  (plain-file
   "AGENTS.md"
   (string-append
    "# This computer\n\n"
    "The site at " root " declares this machine and home. "
    "The shared dots framework (Guix, Guile and GOOPS) is at " framework
    ". For how anything here is set up, or a change to it (packages, services, "
    "desktop, agents, themes, models), read the dots skill and ask the dots MCP server "
    "rather than guessing from files under ~/.config: those are built from " root
    " and read-only.\n\n"
    "Keep personal changes in " root " and reusable framework changes in "
    framework ". Check with the dots `build` and `diff` tools. "
    "The user applies it.\n\n"
    "Use the project-store skill to record retained generated artifacts and "
    "report project disk usage. Before cleanup, show exact paths or a manifest, "
    "the command and expected impact. Only delete within the authorized scope.\n\n"
    "`dots-crash` lists programs that crashed here; `dots-crash ID` opens one with the "
    "diagnose-crash skill. `dots-theme` lists and switches themes; `dots-profile` lists and switches profiles (gaming and the like). `dots-agents` reports "
    "each agent's sessions and tokens.\n")))
