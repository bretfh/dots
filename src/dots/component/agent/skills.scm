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

(define* (dots-instructions root #:key framework include (skills '()))
  (plain-file
   "AGENTS.md"
   (string-append
    "# This computer\n\n"
    (if include
        (string-append "For questions or changes to this Guix setup, use this guide.\n\n"
                       include "\n\n")
        (string-append "For questions or changes to this Guix setup, load the dots skill first. "
                       "If no skill tool is available, read " framework "/skills/dots/SKILL.md. "
                       "It includes a complete site with a user-specific desktop and command.\n\n"))
    "The site is " root "/site.scm. The framework is " framework ". "
    "Use the dots MCP server to trace declarations. Check installed choices "
    "with dots-home and running programs in the actual session.\n\n"
    "Edit personal choices in the site. Set shared choices once on the desktop. "
    "Keep unrelated files intact. Run the dots MCP build tool for each affected "
    "Home and pass its generation to diff against the current login. "
    "The user applies changes.\n"
    (if (member "project-store" (map skill-name skills))
        "\nUse the project-store skill to record retained artifacts and report disk usage. Show paths, command and impact before cleanup.\n"
        "")
    (if (member "diagnose-crash" (map skill-name skills))
        "\nUse dots-crash to list crashes and dots-crash ID to diagnose one.\n"
        ""))))
