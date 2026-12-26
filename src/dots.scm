;;; The public site API and an optional desktop usable on stock Guix.
(define-module (dots)
  #:use-module ((dots tools methods) #:select (method-chain))
  #:use-module (dots build home)
  #:use-module (dots build vm)
  #:use-module (dots site services crash)
  #:use-module (dots component import)
  #:use-module (dots site)
  #:use-module (dots site user)
  #:use-module (dots site machine)
  #:use-module (dots command)
  #:use-module (dots component intent)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module (dots home)
  #:use-module (dots site input)
  #:use-module (dots component shell base)
  #:use-module (dots desktop profile base)
  #:use-module (dots desktop theme ef-dream)
  #:use-module (dots desktop terminal alacritty)
  #:use-module (dots component shell bash)
  #:use-module (dots desktop editor emacs)
  #:use-module (dots desktop bar eww)
  #:use-module (dots component shell fish)
  #:use-module (dots desktop picker fuzzel)
  #:use-module (dots desktop toolkit gtk)
  #:use-module (dots desktop lock gtklock)
  #:use-module (dots desktop notifier mako)
  #:use-module (dots desktop session niri)
  #:use-module (dots desktop session sway)
  #:use-module (dots desktop wallpaper swaybg)
  #:use-module (dots desktop idler swayidle)
  #:use-module (dots desktop editor vim)
  #:use-module (dots desktop bar waybar)
  #:use-module (dots desktop terminal wezterm)
  #:use-module (dots component shell zsh)
  #:use-module (dots component agent models)
  #:use-module (dots component agent base)
  #:use-module (dots component agent claude-code)
  #:use-module (dots component agent qwen-code)
  #:use-module (dots component agent codex)
  #:use-module (dots component application dots)
  #:use-module (oop goops)
  #:use-module ((dots site services hardening) #:select ((open . allow-port)))
  #:use-module (dots component application guix-publish)
  #:use-module (dots component application jellyfin)
  #:use-module (dots desktop defaults)
  #:use-module (dots desktop picker wofi)
  #:export (server-examples)
  #:re-export (method-chain guix-publish jellyfin default-desktop wofi intent intent? intent-name intent-description intent-command
               intent-requires intent-file? intent-unavailable intent-native? intent-argument intent-choices intent-prefix intent-scope
               component-intents desktop-intents
               component-commands desktop-commands user-remaps
               command command? command-name command-description
               command-invocation command-requires command-file? command-unavailable
               command-native? command-argument command-choices command-prefix
               command-scope
               ef-dream niri sway <sway> waybar <waybar> eww <eww> eww-style <swaybg> fuzzel mako gtk gtklock swaybg
               swayidle <swayidle> alacritty wezterm <wezterm> emacs vanilla-emacs <emacs> vim bash fish zsh
               keyboard mode mode? mode-name mode-effect profile remap profile-effect model mcp-server skill
               agent claude-code qwen-code codex system-codex site-tools
               with-site-tools site-update-scripts project-store-skill crash-skill
               agent-servers agent-models agent-skills
               environment environment-scripts allow-port package-group crash-capture-services
               machine-timezone machine-keyboard machine-firewall machine-ssh machine-address
               machine-file-systems machine-swap-devices machine-package-groups
               user-comment user-groups user-shells user-home-directory user-dots
               user-package-groups desktop-asset desktop-assets desktop-mcp-servers
               desktop-theme desktop-compositors declared-servers desktop-applications desktop-roles desktop-all desktop-alternatives
               <application> component-implementation
               site framework-root site? site-machines site-users site-root load-site
               guest-system workstation-system hardened
               define-machine machine machine-named machine-host-name machine-users machine-groups machine-services machine-packages
               user user-name user-desktop user-components home-components? home-members user-services user-packages user-environment
               user->account user->home machine->operating-system machine-session-packages
               site-vm select-home select-system select-user select-machine deploy-targets
               <machine> <user> <system-application> machine-applications component-system-services
               component-system-dependencies component-access component-listener component-service-inputs <workstation> <nonguix-workstation> <guest>
               config-inputs define-desktop desktop define-component
               <component> <session> <desktop-environment> <compositor> <editor> <terminal> <notifier> <agent>
               <bar> <picker> <idle> <wallpaper> <toolkit> <lock>
               component-name component-description component-launch component-command component-packages
               component-inputs component-config-files component-services component-uses component-session
               component-home-files component-etc-files component-install-services
               component-servers component-skills component-environment component-autostart
               desktop-source desktop-primaries desktop-session desktop-provider desktop-providers
               desktop-for-session session-environment component-provides session-start open-editor terminal-exec))

;; Each form is both a usable declaration and a specimen for inspection.
;; Do not evaluate text supplied to the CLI.
(define (server-examples)
  "Return pairs of example declarations and the applications they create."
  (define-syntax-rule (examples form ...)
    (list (cons 'form form) ...))
  (examples (guix-publish)
            (jellyfin #:library "/srv/music")))
