;;; Opt-in desktop and update integration for sites.
(define-module (dots component application dots)
  #:use-module (dots site)
  #:use-module (dots tools activity)
  #:use-module ((dots component shell base) #:select (shell-word))
  #:use-module (dots desktop)
  #:use-module (dots component agent base)
  #:use-module (dots component agent skills)
  #:use-module (dots site services crash)
  #:re-export (crash-skill project-store-skill)
  #:use-module (guix gexp)
  #:export (site-update-scripts with-site-tools))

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

(define* (with-site-tools d #:key root machines notes (skills '()) (servers '()))
  "Extend D with inspection of ROOT, the site's notes and optional extra tools."
  (let ((framework (framework-root)))
    (desktop
     (inherit d)
     (skills (cons (dots-skill machines #:notes (and notes (local-file notes)))
                   (append skills (declared-skills d))))
     (instructions (dots-instructions root #:framework framework))
     (mcp-servers
      (append (declared-servers d)
              (list (dots-server framework #:site root
                                 #:load-dirs (site-load-dirs)))
              servers)))))

(define* (dots-server root #:key site (load-dirs '()))
  "Run the framework in ROOT against the declared SITE."
  (unless site (error "expected a site directory"))
  (mcp-server
   (name "dots")
   (command "guix")
   (args (append (list "repl" "--" (string-append root "/mcp/server.scm")
                       root "--site" site)
                 load-dirs))
   (approved '("machines" "desktop" "component" "question" "build" "diff" "generations"))))
