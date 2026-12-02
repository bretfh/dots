(define-module (dots agent skills)
  #:use-module (guix gexp)
  #:use-module (dots deferred)
  #:use-module (dots introspect)
  #:use-module (dots agent base)
  #:export (dots-skill))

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
