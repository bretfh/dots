;;; Opt-in desktop and update integration for sites.
(define-module (dots component application dots)
  #:use-module (dots site)
  #:use-module (dots component)
  #:use-module (dots packages sysutils dots-cli)
  #:use-module (dots tools activity)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module ((dots site machine) #:select (machine-host-name))
  #:use-module (dots desktop)
  #:use-module (dots component agent base)
  #:use-module (dots component agent skills)
  #:use-module (dots site services crash)
  #:re-export (crash-skill project-store-skill)
  #:use-module (guix gexp)
  #:export (site-update-scripts with-site-tools site-tools))

(define* (site-update-scripts #:key (root (site-root)))
  "Create update-home and update-system commands bound to this site."
  (define framework (framework-root))
  (define (command program entry)
    (string-append program "env DOTS_SITE=" (shell-word root)
                   " DOTS_LOAD_PATH=" (shell-word (string-join (site-load-dirs) ":"))
                   " guix " entry " -L " (shell-word (string-append framework "/src"))
                   (string-concatenate
                    (map (lambda (dir) (string-append " -L " (shell-word dir)))
                         (site-load-dirs)))
                   " reconfigure -e " (shell-word (site-expression
                                                     (if (string=? entry "home")
                                                         'update-home 'update-system)))
                   " \"$@\""))
  `(("update-home"
     . ,(reported (command "" "home")
                  #:title "Updating home" #:owner "update-home"
                  #:stage "Building and switching the home generation"
                  #:done "The new home generation is active."
                  #:safe "The current home generation is unchanged."))
    ("update-system"
     . ,(reported (command "sudo -E " "system")
                  #:title "Updating the system" #:owner "update-system"
                  #:stage "Building and switching the system generation"
                  #:done "The new system generation is active."
                  #:safe "The running system is unchanged."))))

(define-component site-cli <application>
  (packages (c) (list dots-cli))
  (launch (c) "dots"))

(define* (site-tools #:key (root (site-root)) notes (skills '()) (servers '()))
  "Attach the CLI, site MCP server, instructions and machine reference to a user.
Capture the site directory while loading site.scm, before selecting a machine."
  (unless root (error "site-tools needs a site directory"))
  (lambda (base machine)
    (unless (and base (pair? (desktop-agents base)))
      (error "site-tools requires an agent on this machine" (machine-host-name machine)))
    (with-site-tools
     base
     #:root root #:machines (list machine) #:notes notes #:skills skills #:servers servers)))

(define (combine-instructions site generated)
  "Preserve personal instructions even for a client that declines site tools."
  (cond ((not site) generated)
        ((not generated) site)
        (else
         (computed-file "agent-instructions.md"
           #~(begin
               (use-modules (ice-9 textual-ports))
               (call-with-output-file #$output
                 (lambda (out)
                   (display (call-with-input-file #$site get-string-all) out)
                   (display "\n\n" out)
                   (display (call-with-input-file #$generated get-string-all) out))))))))

(define* (with-site-tools d #:key root machines notes (skills '()) (servers '()))
  "Extend D with inspection of ROOT, the site's notes and optional extra tools."
  (let ((framework (framework-root)))
    (extend-home
     d
     #:applications (cons site-cli (desktop-applications d))
     #:skills (cons (dots-skill machines #:notes (and notes (local-file notes)))
                    (append skills (declared-skills d)))
     #:instructions
     (lambda (client home)
       (let ((selected (agent-skills client home)))
         (combine-instructions
          (agent-instructions client d)
          (and (member "dots" (map skill-name selected))
               (member "dots" (map mcp-server-name (agent-servers client home)))
               (dots-instructions root #:framework framework #:skills selected
                                  #:include (skill-import client "dots"))))))
     #:servers (append (declared-servers d)
                       (list (dots-server framework #:site root
                                          #:load-dirs (site-load-dirs)))
                       servers))))

(define* (dots-server root #:key site (load-dirs '()))
  "Run the framework in ROOT against the declared SITE."
  (unless site (error "expected a site directory"))
  (mcp-server
   (name "dots")
   (command "guix")
   (args (append (list "repl" "--" (string-append root "/mcp/server.scm")
                       root "--site" site)
                 load-dirs))
   ;; The query and build tools evaluate the editable site.
   (approved '("diff" "generations"))))
