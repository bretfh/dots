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

(define* (dots-instructions root #:key framework (skills '()))
  (plain-file
   "AGENTS.md"
   (string-append
    "# This computer\n\n"
    "The Guix site at " root " declares this machine and Home. "
    "The Dots framework is at " framework ". "
    "Read the dots skill and ask the dots MCP server about the declarations. "
    "Use commands and explain to identify the provider and source. "
    "Use dots-home to check the installed generation.\n\n"
    "Edit personal choices in " root ". "
    "Check with the dots build and diff tools. The user applies changes.\n"
    (if (member "project-store" (map skill-name skills))
        "\nUse the project-store skill to record retained artifacts and report disk usage. Show paths, command and impact before cleanup.\n"
        "")
    (if (member "diagnose-crash" (map skill-name skills))
        "\nUse dots-crash to list crashes and dots-crash ID to diagnose one.\n"
        ""))))
