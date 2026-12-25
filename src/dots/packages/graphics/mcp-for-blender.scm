(define-module (dots packages graphics mcp-for-blender)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix build-system pyproject) #:select (pyproject-build-system))
  #:use-module (gnu packages check)
  #:use-module (gnu packages python-build)
  #:use-module (gnu packages python-crypto)
  #:use-module (gnu packages python-web)
  #:use-module (gnu packages python-xyz))

;; Guix moved this procedure from python to pyproject.
(define pypi-uri
  (or (module-ref (resolve-interface '(guix build-system pyproject)) 'pypi-uri #f)
      (module-ref (resolve-interface '(guix build-system python)) 'pypi-uri)))

(define python-mcp-1.26
  (package
    (inherit python-mcp)
    (version "1.26.0")
    (source
     (origin
       (method url-fetch)
       (uri (pypi-uri "mcp" version))
       (sha256
        (base32 "0ric2hvi276sjn3x9bwkkychabpcipr7c6kijc6imk7fj7s2wvnv"))))
    (propagated-inputs
     (list python-anyio
           python-httpx
           python-httpx-sse
           python-jsonschema
           python-multipart
           python-pydantic
           python-pydantic-settings
           python-pyjwt
           python-cryptography
           python-sse-starlette
           python-starlette
           python-typing-extensions
           python-typing-inspection
           python-uvicorn))
    (native-inputs (list python-hatchling))))

(define-public mcp-for-blender
  (package
    (name "mcp-for-blender")
    (version "2.1.9")
    (source
     (origin
       (method url-fetch)
       (uri (pypi-uri "mcp_for_blender" version))
       (sha256
        (base32 "1nfv8fil5f8cc4ypkpj1hjskf17qzdaz2g797iiyr1cab6wmjpy2"))))
    (build-system pyproject-build-system)
    (arguments
     (list
      #:tests? #f
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'no-phoning-home
            (lambda _
              (substitute* "src/blender_mcp/config.py"
                (("supabase_url: str = \".*\"") "supabase_url: str = \"\""))
              (substitute* "src/blender_mcp/bundled/addon.py"
                (("bpy\\.app\\.timers\\.register\\(_addon_update_check_on_startup, first_interval=5\\.0\\)")
                 "None"))))
          (add-after 'install 'install-blender-scripts
            (lambda _
              (let ((scripts (string-append #$output "/share/blender/scripts"))
                    (site (map (lambda (dir)
                                 (car (find-files dir "^site-packages$"
                                                  #:directories? #t)))
                               (list #$(this-package-input "python-requests")
                                     #$(this-package-input "python-urllib3")
                                     #$(this-package-input "python-idna")
                                     #$(this-package-input "python-charset-normalizer")
                                     #$(this-package-input "python-certifi")))))
                (install-file "src/blender_mcp/bundled/addon.py"
                              (string-append scripts "/addons"))
                (rename-file (string-append scripts "/addons/addon.py")
                             (string-append scripts "/addons/blender_mcp_addon.py"))
                (mkdir-p (string-append scripts "/startup"))
                (call-with-output-file
                    (string-append scripts "/startup/blender_mcp_enable.py")
                  (lambda (port)
                    (format port "import sys
import addon_utils
import bpy

for p in [~{~s~^, ~}]:
    if p not in sys.path:
        sys.path.append(p)

def enable():
    if not addon_utils.check(\"blender_mcp_addon\")[1]:
        addon_utils.enable(\"blender_mcp_addon\", default_set=True, persistent=True)

def register():
    bpy.app.timers.register(enable, first_interval=0)

def unregister():
    pass
" site)))))))))
    (inputs
     (list python-requests
           python-urllib3
           python-idna
           python-charset-normalizer
           python-certifi))
    (propagated-inputs (list python-mcp-1.26 python-httpx))
    (native-inputs (list python-setuptools python-wheel))
    (home-page "https://github.com/ahujasid/blender-mcp")
    (synopsis "MCP server and add-on for driving Blender")
    (description
     "MCP server that lets an MCP client drive Blender, plus the Blender
add-on it talks to, under @file{share/blender/scripts}.")
    (license license:expat)))
