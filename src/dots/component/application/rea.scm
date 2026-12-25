(define-module (dots component application rea)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots component agent base)
  #:use-module (dots packages devel ghidra)
  #:use-module (dots packages devel rea)
  #:use-module ((gnu packages java) #:select (openjdk21))
  #:use-module ((dots packages lang node) #:select (node-24))
  #:export (rea-tools))

(define rea-server
  (mcp-server
   (name "rea")
   (command (file-append node-24 "/bin/node"))
   (args (list (file-append rea "/share/rea/node_modules/rea-agents/scripts/rea.mjs")
               "mcp"))
   (env `(("GHIDRA_INSTALL_DIR" . ,(file-append ghidra "/share/ghidra"))
          ("JAVA_HOME" . ,(gexp-input openjdk21 "jdk"))))))

(define rea-skill
  (skill
   (name "reverse-engineer-anything")
   (directory (file-append rea "/share/rea/node_modules/rea-agents/skills/reverse-engineer-anything"))))

(define-component rea-tools <application>
  (description (c) "Provides Ghidra, REA, the REA server and its agent skill.")
  (launch (c) #f)
  (packages (c) (list ghidra rea))
  (servers (c) (list rea-server))
  (skills (c) (list rea-skill)))
