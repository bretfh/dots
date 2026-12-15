(define-module (dots agent skills)
  #:use-module (guix gexp)
  #:use-module (dots deferred)
  #:use-module (dots introspect)
  #:use-module (dots agent base)
  #:export (dots-skill dots-instructions))

(define* (dots-skill machines #:key notes)
  (skill
   (name "dots")
   (directory
    (file-union "dots-skill"
                `(("SKILL.md" ,(local-file "../../../skills/dots/SKILL.md"))
                  ("reference.md" ,(deferred-text-file
                                    "reference.md"
                                    (lambda () (reference-markdown machines))))
                  ,@(if notes `(("notes.md" ,notes)) '()))))))

(define (dots-instructions root)
  (plain-file
   "AGENTS.md"
   (string-append
    "# This computer\n\n"
    "Its system and home are declared in dots (Guix, with Guile and GOOPS), checked out at "
    root ". For how anything here is set up, or a change to it (packages, services, "
    "desktop, agents, themes, models), read the dots skill and ask the dots MCP server "
    "rather than guessing from files under ~/.config: those are built from " root
    " and read-only.\n\n"
    "A change is an edit in " root ", checked with the dots `build` and `diff` tools. "
    "The user applies it.\n\n"
    "`dots-crash` lists programs that crashed here; `dots-crash ID` opens one with the "
    "diagnose-crash skill. `dots-theme` lists and switches themes; `dots-profile` lists and switches profiles (gaming and the like). `dots-agents` reports "
    "each agent's sessions and tokens.\n")))
