(define-module (dots agent servers)
  #:use-module (guix gexp)
  #:use-module ((gnu packages java) #:select (openjdk21))
  #:use-module (dots agent base)
  #:use-module ((dots packages node) #:select (node-24))
  #:use-module (dots packages ghidra)
  #:use-module (dots packages rea)
  #:use-module (dots packages mcp-for-blender)
  #:export (blender-server rea-server rea-skill 3dpipeline-server dots-server))

(define blender-server
  (mcp-server
   (name "blender")
   (command (file-append mcp-for-blender "/bin/mcp-for-blender"))
   (env '(("DISABLE_TELEMETRY" . "1")))))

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

(define (3dpipeline-server checkout state)
  (mcp-server
   (name "3dpipeline")
   (command (string-append checkout "/bin/3dpipeline-mcp"))
   (env `(("PIPELINE3D_STATE" . ,state)))
   (approved '("capabilities" "jobs" "job_status" "job_result" "artifacts" "audit"
               "review_images" "validate" "prepare" "verify_model" "check_gpu"
               "reconstruct" "review" "register_view" "texture" "lowpoly" "rig"
               "report"))
   (readable (list state))
   (startup-timeout 300)
   (tool-timeout 120)))

(define (dots-server home root person load-dirs)
  (mcp-server
   (name "dots")
   (command (string-append home "/.config/guix/current/bin/guix"))
   (args (append (list "repl" (string-append root "/mcp/server.scm")
                       root (object->string person))
                 load-dirs))
   (approved '("machines" "desktop" "component" "question" "build" "diff" "generations"))))
