;;; guix repl -L src tests/site.scm
(use-modules (dots) (dots component import) (oop goops) (dots desktop mode base)
             ((dots desktop) #:select (desktop-picker desktop-etc-files))
             ((dots site machine) #:select (machine-desktop-services machine-kernel))
             ((gnu packages linux) #:select (linux-libre))
             ((dots desktop) #:select (desktop-packages desktop-autostarts)) (dots desktop theme ef-dream)
             (dots desktop session niri) (dots desktop session sway)
             (dots desktop terminal alacritty) (srfi srfi-1)
             ((guix packages) #:select (package-name)) (dots tools inspect) (dots tools commands)
             (gnu services) (gnu services docker) (gnu home) (gnu system) (gnu bootloader) (gnu bootloader grub)
             (gnu system file-systems) (srfi srfi-64))
(test-begin "site")
(define ada (user #:name "ada"))
(define grace (user #:name "grace"))
(define laptop (machine #:host "laptop" #:users (list ada grace)))
(define tower (machine #:host "tower" #:users (list ada)))
(define lab (site laptop tower))
(test-equal (list ada grace) (site-users lab))
(test-eq grace (select-user lab #:host "laptop" #:user "grace"))
(test-eq ada (select-user lab #:user "ada" #:host "tower"))
(test-assert (home-environment? (select-home lab #:host "tower" #:user "ada")))
(test-equal #() (assq-ref (explain-report (explanation-index ada laptop) "boot") 'matches))
(test-equal '() (deploy-targets lab))
(test-error (select-system lab #:host "tower"))
(test-error (select-user lab #:host "tower" #:user "grace"))
(test-error (select-machine lab #:host "missing"))
(test-error (site laptop laptop))
(test-error (site (machine #:host "h" #:users (list ada ada))))
(test-error (machine #:host "a" #:host "b"))
(test-error (machine #:host "h" #:address "example"))
(test-error (user #:name "ada" #:unknown #f))
(test-error (user))
(test-error (select-home lab #:host "tower" #:host "laptop"))
(test-error "imports are component instances" #t
  (user #:name "ada" #:dots "." #:programs '(emacs)))
(test-error "reject parent in explicit target" #t
  (explicit-files "." '(("../escape" "readme.org"))))
(test-error "reject parent in source" #t
  (explicit-files "." '(("init.el" "../escape"))))
(test-error (validate-targets '(("a/b" input) ("a" generated))))
(test-error (validate-targets '(("a" generated) ("a" input))))
(define test-loader
  (bootloader-configuration (bootloader grub-bootloader) (targets '("/dev/sda"))))
(define test-root
  (file-system (mount-point "/") (device "/dev/sda1") (type "ext4")))
(define-machine custom <guest>
  #:bootloader test-loader #:file-systems (list test-root)
  #:timezone "America/New_York" #:kernel-arguments '("debug"))
(let ((os (machine->operating-system custom)))
  (test-eq "explicit bootloader overrides guest default" test-loader
    (operating-system-bootloader os))
  (test-equal "instance replaces guest disk and keeps Guix mounts"
    (cons test-root %base-file-systems) (operating-system-file-systems os))
  (test-equal "instance timezone" "America/New_York" (operating-system-timezone os))
  (test-assert "instance arguments extend guest policy"
    (every (lambda (arg) (member arg (operating-system-user-kernel-arguments os)))
           '("debug" "console=ttyS0,115200" "slab_nomerge"))))
(test-error "reject unknown machine input" #t (machine #:host "test" #:unknown #t))
(define-class <regional> (<guest>)
  (zone #:init-keyword #:zone #:getter regional-zone))
(define-method (machine-timezone (m <regional>)) (regional-zone m))
(test-equal "a subclass can define and consume its own inputs" "Europe/London"
  (operating-system-timezone
   (machine->operating-system (machine #:class <regional> #:host "lab" #:zone "Europe/London"))))
(define deployment
  (site laptop (machine #:host "vm" #:users (list ada)
                                          #:address "192.0.2.1" #:class <guest>)))
(test-equal "vm" (operating-system-host-name (select-system deployment #:host "vm")))
(test-equal 1 (length (deploy-targets deployment)))
(define-desktop niri-only (theme ef-dream) (compositor niri) (terminal alacritty))
(define-desktop sway-only (theme ef-dream) (compositor sway))
(define-desktop both (inherit niri-only) (compositor sway niri))
(define (login-packages . desktops)
  (let ((users (map (lambda (name d) (user #:name name #:desktop d))
                    (take '("ada" "lin" "grace") (length desktops)) desktops)))
    (map package-name
         (machine-packages (machine #:host "desk" #:class <guest> #:users users)))))
(test-equal "terminal stays out of the System profile" '("niri") (login-packages niri-only))
(test-equal "replacing a compositor replaces the login entry" '("sway") (login-packages sway-only))
(test-equal "shared sessions and alternatives appear once" '("sway" "niri")
  (login-packages both niri-only sway-only))
(test-equal "no desktop, no sessions" '() (login-packages #f))
(test-assert "replacing a desktop drops its helpers"
  (and (member "brightnessctl" (desktop-packages niri-only))
       (member "xwayland-satellite" (desktop-packages niri-only))
       (not (member "xwayland-satellite" (desktop-packages sway-only)))
       (not (member "alacritty" (desktop-packages sway-only)))))
(define workstation-user (user #:name "ada" #:desktop niri-only))
(define (login-owner m)
  (let* ((data (explanation-index workstation-user m))
         (report (explain-report data "niri" #:packages-only? #t)))
    (assq-ref (vector-ref (assq-ref report 'matches) 0) 'login-package)))
(test-equal "Home alone does not claim a System entry" #f
  (login-owner (machine #:host "desk" #:users (list workstation-user))))
(test-equal "explain shows the package providing the login entry" "niri"
  (login-owner (machine #:host "desk" #:class <guest> #:users (list workstation-user))))

;; A complete environment needs no components for its native roles.
(define-component integrated <desktop-environment>
  (packages (c) '("hello"))
  (provides (c) '(bar picker lock idler wallpaper)))
(define-component panel <bar>)
(define-component menu <picker>)
(define-component invalid <desktop-environment>
  (provides (c) '(unknown)))
(define-desktop standalone (theme ef-dream) (session integrated))
(define-desktop assembled (theme ef-dream) (session niri integrated)
  (bar panel) (picker menu))
(test-equal "one provider, one installation" '("hello") (desktop-packages standalone))
(test-eq "standalone picker" integrated (desktop-provider standalone 'picker))
(test-assert "absent role stays absent" (not (desktop-provider standalone 'notifier)))
(test-equal "no separate processes for built-ins" '() (desktop-autostarts standalone))
(test-eq "assembled picker" menu (desktop-provider assembled 'picker))
(test-eq "the other session brings its own picker" integrated
  (desktop-provider assembled 'picker #:session integrated))
(test-equal "external bar runs in assembled desktop" '("panel") (desktop-autostarts assembled))
(test-equal "switching to an integrated session suppresses external providers"
  (list integrated) (desktop-primaries (desktop-for-session assembled integrated)))
(test-error "unknown behavior" #t (desktop (theme ef-dream) (session invalid)))
(test-error "unknown query" #t (desktop-provider assembled 'unknown))
(define standalone-owner (user #:name "ada" #:desktop standalone))
(define standalone-index
  (explanation-index standalone-owner (machine #:host "desk" #:users (list standalone-owner))))
(test-equal "inspection resolves a built-in role" "integrated"
  (assq-ref (vector-ref (assq-ref (explain-report standalone-index "picker") 'matches) 0)
            'selected))
(test-equal "selecting a built-in does not invent a picker binary" #()
  (assq-ref (explain-report standalone-index "picker" #:packages-only? #t) 'matches))

(define-machine studio <machine>)
(define-machine relay <guest> #:address "192.0.2.9")
(test-eq "named machine" studio (machine-named (site studio) "studio"))
(test-equal "deployment address" "192.0.2.9" ((@ (dots site machine) machine-address) relay))
;; Both the public constructors and GOOPS specializations use this path.
(define-class <author> (<user>))
(define-class <desk> (<guest>))
(define (baseline uclass mclass)
  (let* ((u (user #:class uclass #:name "ada" #:desktop default-desktop))
         (m (machine #:class mclass #:host "laptop" #:users (list u)))
         (d (user-desktop u m)))
    (list (map component-name (desktop-primaries d))
          (map package-name (machine-session-packages m))
          (map (lambda (p) (package-name (if (pair? p) (car p) p))) (user-packages u m))
          (map (compose (@ (gnu services) service-type-name) (@ (gnu services) service-kind))
               (append (machine-desktop-services m) (user-services u m)))
          (desktop-source d 'pickers))))
(test-equal "subclasses inherit the same desktop and services"
  (baseline <user> <guest>) (baseline <author> <desk>))
(test-eq "workstations use stock Guix by default" linux-libre (machine-kernel (make <workstation>)))
(test-eq "default provider" fuzzel (desktop-picker default-desktop))
(define-desktop choices
  (inherit default-desktop) (session niri (with-components sway #:picker wofi #:idler #f) integrated)
  (modes (list (mode (name 'play) (traits '(awake))))))
(test-eq "session override" wofi (desktop-picker (desktop-for-session choices sway)))
(test-eq "built-in getter" integrated (desktop-picker (desktop-for-session choices integrated)))
(test-equal "view preserves declaration" (desktop-source choices 'pickers)
  (desktop-source (desktop-for-session choices integrated) 'pickers))
(test-eq "removed session loses its overrides" fuzzel
  (desktop-picker (desktop (inherit choices) (session niri))))
(test-error "unknown component" #t (with-components sway #:piker fuzzel))
(test-error "cannot replace native roles accidentally" #t
  (with-components integrated #:picker fuzzel))
(test-error "wrong component type" #t (with-components sway #:picker vim))
(define tables (session-mode-plans choices))
(test-equal "mode bound to the selected idler" '("awake/swayidle")
  (map car (assoc-ref (assoc-ref tables "niri") "play")))
(test-eq "native idle without support" 'awake (assoc-ref (assoc-ref tables "integrated") "play"))
(test-eq "disabled idler" 'awake (assoc-ref (assoc-ref tables "sway") "play"))
(test-error "no usable session" #t
  (session-mode-plans (desktop (inherit choices) (session integrated))))
(test-eq "default instance name" 'alacritty (component-name (make <alacritty>)))
(define alt (make <alacritty> #:name 'console))
(test-equal "instance uses implementation package" '("alacritty") (component-packages alt))
(test-assert "launch and generated config agree"
  (string-contains (component-launch alt) (caar (component-config-files alt default-desktop))))
(define-component writing-tools <application>
  (packages (c) '("hello"))
  (servers (c) (list (mcp-server (name "demo") (command "hello"))))
  (etc-files (c d) (list (list "shared" (symbol->string (component-name c))))))
(define-desktop writing (theme ef-dream) (applications (list writing-tools)))
(define without (desktop (inherit writing) (applications '())))
(test-equal "dropping an application drops all its contributions" '(() () ())
  (list (desktop-packages without) (desktop-mcp-servers without) (desktop-etc-files without)))
(test-equal "application server" 1 (length (desktop-mcp-servers writing)))
(define augmented
  (desktop (inherit writing) (mcp-servers (list (mcp-server (name "extra") (command "hello"))))))
(test-equal "inherited applications contribute once" 2
  (length (desktop-mcp-servers (desktop (inherit augmented) (theme ef-dream)))))
(test-equal "removing apps keeps the site's own servers" (declared-servers augmented)
  (desktop-mcp-servers (desktop (inherit augmented) (applications '()))))
(define author (user #:name "writer" #:desktop writing))
(define-method (user-package-groups (u <author>) m)
  (list (package-group 'writing '("hello"))))
(define collaborator (user #:class <author> #:name "cowriter" #:desktop writing))
(define shared (machine #:host "desk" #:class <guest> #:users (list author collaborator)))
(test-equal "identical etc contributions share one service" 1
  (length (machine-desktop-services shared)))
(test-error "different providers for a shared etc path" #t
  (machine-desktop-services
   (machine #:host "desk" #:class <guest>
            #:users (list author (user #:name "different"
                                #:desktop (desktop (inherit writing)
                                   (applications (list (make <writing-tools> #:name 'other)))))))))
(test-equal "both reasons survive deduplication" '("writing-tools" "writing")
  (map (lambda (row) (assq-ref row 'name))
       (vector->list (assq-ref (explain-report (explanation-index collaborator shared)
                                               "hello" #:packages-only? #t)
                              'matches))))
(test-equal "one package per target" 1 (length (user-packages collaborator shared)))

(define-component static-tool <application>
  (packages (c) '())
  (config-files (c d)
    (list (list "demo/tool" ((@ (guix gexp) file-append) linux-libre "/demo")))))
(define styles (desktop (theme ef-dream) (applications (list static-tool))))
(test-assert "same package file in two renders is independent of the theme"
  (let ((file (lambda () (cadar (component-config-files static-tool styles)))))
    ((@@ (dots desktop theme switch) same-file?) (file) (file))))
(define-class <counted-user> (<user>))
(define seen '())
(define-method (user-desktop (u <counted-user>) m)
  (set! seen (cons (list (user-name u) (machine-host-name m)) seen))
  (next-method))
(define shared-user (user #:class <counted-user> #:name "test" #:desktop both))
(define hosts
  (site (machine #:host "one" #:users (list shared-user grace))
              (machine #:host "two" #:users (list shared-user))))
(select-home hosts #:host "one" #:user "test")
(test-equal "only the requested desktop is evaluated, once" '(("test" "one")) seen)
(select-home hosts #:host "two" #:user "test")
(test-equal "same user on a different host" '(("test" "two") ("test" "one")) seen)

(define worker (user #:name "worker" #:applications (list writing-tools)
                     #:packages '("rust:cargo")))
(define node (machine #:host "node" #:users (list worker) #:class <guest>))
(test-assert "no desktop required for a headless application"
  (and (not (user-desktop worker node))
       (null? (machine-session-packages node))
       (= 1 (length (desktop-mcp-servers (user-components worker node))))
       (= 1 (length (machine-desktop-services node)))
       (home-environment? (select-home (site node)
                                       #:host "node" #:user "worker"))))
(define worker-index (explanation-index worker node))
(define (why-count query)
  (vector-length (assq-ref (explain-report worker-index query #:packages-only? #t) 'matches)))
(test-equal "qualified output is searchable" 1 (why-count "rust:cargo"))
(test-equal "another output is not implied" 0 (why-count "rust:bad-output"))
(test-equal "headless application contributes its package" 1 (why-count "hello"))

(define root (mkdtemp "/tmp/dots-instances-XXXXXX"))
(define (add-file dir file)
  (mkdir (string-append root "/" dir))
  (call-with-output-file (string-append root "/" dir "/" file)
    (lambda (p) (display "fixture" p))))
(add-file "work" "wezterm.lua")
(add-file "play" "wezterm.lua")
(add-file "vim" "vimrc")
(for-each
 (lambda (component)
   (test-assert "conventional inputs live on the component"
     (procedure? (component-inputs component))))
 (list emacs vim wezterm))
(define work (make <wezterm> #:name 'work))
(define play (make <wezterm> #:name 'play))
(define (plans d)
  (user-file-plans (user #:name "writer" #:dots root #:desktop d) laptop))
(test-equal "unrelated imports survive adding and changing a desktop"
  '((vim) (vim) (vim) (vim))
  (map (lambda (d) (map car (plans d)))
       (list #f default-desktop (desktop (inherit default-desktop) (editor vim)) #f)))
(define terminals (desktop (inherit default-desktop) (terminal work) (applications (list play))))
(test-equal "two native instances have independent files"
  '("work/wezterm.lua" "play/wezterm.lua" "vim/vimrc")
  (map car (append-map third (plans terminals))))
(test-equal "instance starts from its own file"
  "wezterm --config-file ~/.config/play/wezterm.lua start --" (terminal-exec play))
(test-error "invalid instance name cannot become a shell command" #t
  (component-launch (make <wezterm> #:name 'bad/name)))

(define (bindings-for view)
  (map (lambda (s)
         (let ((v (desktop-for-session view s)))
           (list (component-name (desktop-picker v))
                 (and=> (assq 'picker (component-uses s v)) third))))
       (list niri sway integrated)))
(define assembled (desktop (inherit default-desktop) (session niri sway integrated)))
(test-equal "same picker on both compositors, integrated desktop owns its own"
  '((fuzzel "fuzzel --terminal 'alacritty -e'") (fuzzel "fuzzel --terminal 'alacritty -e'") (integrated #f)) (bindings-for assembled))
(test-equal "one picker change reaches both even in reverse order"
  '((wofi "wofi --show=drun") (wofi "wofi --show=drun") (integrated #f))
  (bindings-for (desktop (inherit assembled) (session integrated sway niri) (picker wofi))))
(test-equal "the same manual lock is available from either compositor"
  '("sh ~/.config/gtklock/lock -d" "sh ~/.config/gtklock/lock -d")
  (map (lambda (s) (third (assq 'lock (component-uses s (desktop-for-session assembled s)))))
       (list niri sway)))
(test-equal "both sessions use the selected editor with their native modifier"
  '(("Mod+E" "emacs" open-editor) ("Mod4+E" "emacs" open-editor))
  (map (lambda (s)
         (cdr (assq 'editor (component-uses s (desktop-for-session assembled s)))))
       (list niri sway)))
(define native (make <sway> #:config "sway/custom"))
(define native-desk (desktop (inherit default-desktop) (session native)))
(test-equal "handwritten Sway owns its bindings" '() (component-uses native native-desk))
(test-assert "no managed startup claimed for a native session"
  (not (session-start native waybar native-desk)))
(add-file "sway" "layout")
(define layout (make <sway> #:include "sway/layout"))
(define composed (desktop (inherit assembled) (assets root) (session niri layout)))
(define outputs (component-config-files layout composed))
(test-equal "native include is independent of theme state"
  '("sway/config" "sway/layout") (map car outputs))
(test-assert "generated Sway includes the selected actions without a theme symlink"
  (let ((config ((@ (guix gexp) plain-file-content) (cadar outputs))))
    (every (lambda (s) (string-contains config s))
           '("exec waybar" "Mod4+D exec fuzzel" "Mod4+E exec emacs" "Mod4+Escape exec sh"
             "exec sh ~/.config/swayidle/start" "include ~/.config/sway/layout"))))

(define-class <lab-member> (<user>))
(define-method (user-groups (u <lab-member>) m) '("writers"))
(define member-site
  (site (machine #:class <guest> #:host "library"
                                  #:users (list (user #:name "ada" #:class <lab-member>)))))
(test-assert "machines declare requested groups"
  (member "writers" (map (@ (gnu system shadow) user-group-name)
                         (operating-system-groups (select-system member-site #:host "library")))))

(test-assert "explicit VM target supports a Home-only user"
  (operating-system? (site-vm lab #:host "laptop" #:user "grace")))
(test-error "VM leaves original inventory Home-only" #t (select-system lab #:host "laptop"))
(test-error "VM rejects a user on another machine" #t
  (site-vm lab #:host "tower" #:user "grace"))

(define (command-rows d)
  (let* ((u (user #:name "reader" #:desktop d))
         (m (machine #:host "book" #:users (list u))))
    (vector->list (assq-ref (command-report (explanation-index u m)) 'commands))))
(let* ((u (user #:name "reader" #:desktop choices))
       (m (machine #:host "book" #:users (list u)))
       (index (explanation-index u m))
       (rows (vector->list (assq-ref (command-report index) 'commands)))
       (native (filter (lambda (row) (equal? "native-only" (assq-ref row 'invocation))) rows)))
  (test-equal "native commands are discoverable"
    '("lock-screen" "pick-application")
    (sort (map (lambda (row) (assq-ref row 'name)) native) string<?))
  (test-assert "no fake external launcher or key"
    (every (lambda (row)
             (and (equal? "integrated" (assq-ref row 'provider))
                  (not (assq-ref row 'command))
                  (equal? #() (assq-ref row 'bindings))
                  (string? (assq-ref row 'unavailable))))
           native))
  (test-equal "command spelling in help" (length rows)
    (vector-length (assq-ref (explain-report index "command") 'matches))))
(test-error "native command cannot also launch"
  #t (command #:name 'bad #:description "Invalid" #:native? #t #:command "true"))
(define (picker-commands d)
  (filter-map (lambda (i)
                (and (assq-ref i 'command) (equal? "pick-application" (assq-ref i 'name))
                     (list (assq-ref i 'program) (assq-ref i 'provider)
                           (assq-ref i 'command) (assq-ref i 'bindings))))
              (command-rows d)))
(test-equal "commands and actual keystrokes follow the session"
  '(("niri" "fuzzel" "fuzzel --terminal 'alacritty -e'" #("Mod+D"))
    ("sway" "wofi" "wofi --show=drun" #("Mod4+D")))
  (picker-commands choices))
(test-equal "changing one declaration updates both, with no external native picker"
  '(("sway" "wofi" "wofi --show=drun" #("Mod4+D"))
    ("niri" "wofi" "wofi --show=drun" #("Mod+D")))
  (picker-commands (desktop (inherit assembled) (session integrated sway niri) (picker wofi))))
(define (editor-row d)
  (find (lambda (i) (equal? (assq-ref i 'name) "open-editor")) (command-rows d)))
(test-equal "plain Emacs has no daemon dependency" #()
  (assq-ref (editor-row default-desktop) 'requires))
(test-equal "configured Emacs names its daemon" #("emacs-daemon")
  (assq-ref (editor-row (desktop (inherit default-desktop)
                                  (editor (make <emacs> #:daemon? #t)))) 'requires))
(test-equal "Vim names the selected terminal" #("wezterm")
  (assq-ref (editor-row (desktop (inherit default-desktop) (editor vim) (terminal wezterm))) 'requires))
(test-equal "a missing prerequisite stays visible" "Vim needs a terminal."
  (assq-ref (editor-row (desktop (inherit default-desktop) (editor vim) (terminal))) 'unavailable))
(test-error "reject missing command implementation" #t
  (command #:name 'oops #:description "No command"))
(test-error "reject conflicting command states" #t
  (command #:name 'oops #:description "Conflict" #:command "true" #:unavailable "No"))
(define-component collision <application>
  (commands (c d) (list (command #:name 'open-editor #:description "Conflict" #:command "false"))))
(test-error "no implicit override by an application" #t
  (desktop-commands (desktop (inherit default-desktop) (applications (list collision)))))
(define cache (machine #:host "cache" #:class <guest>
                       #:applications (list (guix-publish))))
(define server-site (site cache))
(test-assert "server needs no Home"
  (operating-system? (site-vm server-site #:host "cache")))
(test-error "server rejects an unknown login" #t
  (site-vm server-site #:host "cache" #:user "missing"))
(test-equal "machine inspection without a user" 1
  (vector-length (assq-ref (explain-report (machine-index cache) "guix-publish") 'matches)))
(test-equal "a headless server exposes its health check"
  "check-guix-publish"
  (assq-ref (vector-ref (assq-ref (command-report (machine-index cache)) 'commands) 0) 'name))
(test-error "desktop components are not system applications" #t
  (machine #:host "bad" #:class <guest> #:applications (list emacs)))
(test-error "reject two listeners on the same address" #t
  (machine->operating-system
   (machine #:host "bad" #:class <guest>
            #:applications
            (list (guix-publish #:port 8096)
                  (jellyfin #:library "/srv/music" #:image "example/jellyfin:v1")))))
(test-error "reject duplicate input owner" #t
  (user #:name "ada" #:dots "." #:programs (list vim vim)))
(test-equal "exact file destinations do not require a component"
  '(("custom/config" "readme.org"))
  (explicit-files "." '(("custom/config" "readme.org"))))
(test-assert "theme is opt-in"
  (not (assoc "emacs/theme.el" (component-config-files emacs default-desktop))))
(test-assert "theme bridge is separate from site configuration"
  (assoc "dots/emacs/theme.el"
         (component-config-files (make <emacs> #:theme? #t) default-desktop)))

(let* ((docker (service docker-service-type))
       (media (jellyfin #:library "/srv/music" #:image "example/jellyfin:v1"))
       (host (machine #:host "player" #:class <guest> #:services (list docker)
                      #:applications (list media)))
       (services (operating-system-user-services (machine->operating-system host))))
  (test-equal "keep the site's Docker service exactly once" (list docker)
    (filter (lambda (s) (eq? (service-kind s) docker-service-type)) services))
  (test-assert "supply each missing application dependency once"
    (every (lambda (type) (= 1 (count (lambda (s) (eq? type (service-kind s))) services)))
           (component-system-dependencies media))))

(let* ((network '("192.0.2.0/24"))
       (server (machine #:host "server" #:class <guest>
                        #:applications (list (guix-publish #:access network))))
       (index (machine-index server)))
  (test-equal "advertise the chosen clients, even without a Home" (list->vector network)
    (assq-ref (vector-ref (assq-ref (explain-report index "guix-publish") 'matches) 0)
              'access))
  (test-equal "networking reflects the application's source network" (list->vector network)
    (assq-ref (vector-ref
               (assq-ref (vector-ref (assq-ref (explain-report index "networking") 'matches) 0)
                         'rules) 0)
              'from)))
(test-error "a wildcard listener requires explicit clients" #t
  (machine->operating-system (machine #:host "server" #:class <guest>
                             #:applications (list (guix-publish #:listen "0.0.0.0")))))
(test-error "a malformed client network fails before building" #t
  (machine-index (machine #:host "server" #:class <guest>
                          #:applications (list (guix-publish #:access '("192.0.2.0/33"))))))
(test-error "keep writable state out of the media library" #t
  (jellyfin #:library "/srv" #:state "/srv/config" #:image "example/media:v1"))
(test-error "reject parent traversal in volume paths" #t
  (jellyfin #:library "/srv/../" #:image "example/media:v1"))

(test-assert "a library alone selects a pinned image and local listener"
  (let ((app (jellyfin #:library "/srv/music")))
    (and (string-contains (component-description app) "@sha256:")
         (equal? (component-listener app) '("127.0.0.1" 8096)))))
(test-error "library path cannot inject another mount option" #t
  (jellyfin #:library "/srv/music,readonly=false"))

;; Published container ports can skip the input chain after destination NAT.
;; Check both filtering stages of the generated firewall.
(let* ((endpoint ((@ (dots site machine) application-endpoints)
                  (machine #:host "media" #:class <guest>
                           #:applications (list (jellyfin #:library "/srv/music"
                                                         #:access '("192.0.2.0/24"))))))
       (guest ((@ (guix gexp) plain-file-content)
               ((@@ (dots site services hardening) ruleset) '() endpoint))))
  (test-assert "filter local destinations before Docker rewrites the published port"
    (and (string-contains guest "hook prerouting priority -110")
         (string-contains guest
           "fib daddr type local tcp dport 8096 ip saddr != { 192.0.2.0/24 } drop")))
  (test-assert "the input chain restricts the same source network"
    (string-contains guest "ip saddr { 192.0.2.0/24 } tcp dport 8096 accept")))
(define failures (test-runner-fail-count (test-runner-current)))
(test-end "site")
(exit (zero? failures))
