(define-module (dots component application blender)
  #:use-module (guix gexp)
  #:use-module (dots component)
  #:use-module (dots component agent base)
  #:use-module (dots packages graphics mcp-for-blender)
  #:use-module ((guix packages) #:select (package-version))
  #:use-module ((guix utils) #:select (version-major+minor))
  #:use-module ((gnu packages graphics) #:select (blender))
  #:export (blender-mcp))

(define blender-server
  (mcp-server
   (name "blender")
   (command (file-append mcp-for-blender "/bin/mcp-for-blender"))
   (env '(("DISABLE_TELEMETRY" . "1")))))

(define-component blender-mcp <application>
  (description (c) "Installs Blender with its add-on, startup script and MCP server.")
  (launch (c) "blender")
  (packages (c) (list blender mcp-for-blender))
  (servers (c) (list blender-server))
  (config-files (c d)
    (let ((dir (string-append "blender/" (version-major+minor (package-version blender))
                              "/scripts/")))
      (map (lambda (file)
             (list (string-append dir file)
                   (file-append mcp-for-blender "/share/blender/scripts/" file)))
           '("addons/blender_mcp_addon.py" "startup/blender_mcp_enable.py")))))
