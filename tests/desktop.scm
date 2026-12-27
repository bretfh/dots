;;; guix repl -L src tests/desktop.scm
(use-modules (oop goops) (srfi srfi-1) (srfi srfi-64)
             (guix gexp) (gnu home) (gnu services)
             (json) (dots tools inspect) (dots tools commands)
             (dots component) (dots desktop) (dots tools methods)
             (dots site machine) (dots component import) (dots site) (dots site user)
             (dots desktop session niri) (dots desktop session sway)
             (dots desktop terminal alacritty) (dots desktop terminal wezterm)
             (dots desktop editor vim) (dots desktop editor emacs)
             (dots desktop notifier mako)
             ((dots) #:select (default-desktop user waybar mode)))

(define-desktop fixture
  (inherit default-desktop)
  (session niri sway)
  (editor (make <emacs> #:daemon? #t))
  (applications (list vim))
  (modes (list (mode (name 'gaming) (traits '(quiet))))))

(define assets (string-append (framework-root) "/examples/dots"))
(define owner (user #:name "ada" #:desktop fixture #:dots assets))
(define machine ((@ (dots) machine) #:host "laptop" #:users (list owner)))
(define machines (list machine))
(define d (user-desktop owner machine))
(define vi (desktop (inherit d) (editors (list vim)) (applications (list emacs))))
(define (files d) (desktop-config-files d))
(define (content d path)
  (plain-file-content (cadr (assoc path (files d)))))
(define (services d)
  (map (compose service-type-name service-kind) (desktop-services d)))
(define (named cs name)
  (find (lambda (c) (eq? name (component-name c))) cs))

(test-begin "desktop")
(define runner (test-runner-current))

(define-desktop swapped
  (inherit d)
  (editor vim) (applications (list emacs)))

(test-equal "short role form" (desktop-editors vi) (desktop-editors swapped))
(test-equal "explicitly clear an inherited role" '()
  (desktop-editors (desktop (inherit d) (editor))))
(test-error "reject repeated program" #t (desktop (inherit d) (editor emacs emacs)))
(test-error "reject wrong kind of program" #t (desktop (inherit d) (editor niri)))
(test-error "reject short and long forms together" #t
  (macroexpand '(desktop (inherit d) (editor emacs) (editors (list vim)))))
(test-error "reject unknown question" #t
  (macroexpand '(define-component broken <editor> (missing (c) #f))))
(test-error "reject wrong question arity" #t
  (macroexpand '(define-component broken <editor> (uses (c) #f))))
(test-equal "retain an inherited source" (desktop-source d 'terminals)
  (desktop-source swapped 'terminals))
(test-eq "new source for an override" 'swapped (car (desktop-source swapped 'editors)))
(test-eq "inherited desktop" 'default-desktop (car (desktop-source d 'pickers)))
(test-eq "machine-specific desktop" 'fixture (car (desktop-source d 'editors)))
(test-assert "source file and line"
  (let ((source (desktop-source d 'editors)))
    (and (string-suffix? "desktop.scm" (second source)) (positive? (third source)))))

(define index (explanation-index (car (machine-users machine)) machine))
(define* (matches name #:optional packages?)
  (vector->list (assq-ref (explain-report index name #:packages-only? packages?) 'matches)))
(define (field name key) (assq-ref (car (matches name)) key))
(test-equal "primary editor" "emacs" (field "editor" 'selected))
(test-equal "key to role" "editor" (field "Mod+E" 'opens))
(test-equal "key to command" "spawn-sh \"sh ~/.config/dots/emacs/emacsclient -c -n\"" (field "Mod+E" 'action))
(test-equal "workspace shortcut" "focus-workspace 10" (field "Mod+0" 'action))
(test-assert "portable help cards"
  (let ((cards (help-cards index)))
    (and (equal? cards (call-with-input-string (object->string cards) read))
         (member "emacs" (third (assoc "editor" cards))))))
(test-equal "shell command" "sh ~/.config/dots/emacs/emacsclient -t" (field "editor" 'command))
(test-equal "window command" (desktop-editor-launch d) (assq-ref (vector-ref (field "editor" 'launches) 0) 'launch))
(test-equal "shortcut and explanation agree" "Mod+E"
  (assq-ref (find (lambda (a) (equal? "niri" (assq-ref a 'program)))
                  (vector->list (field "editor" 'uses))) 'location))
(test-equal "direct profile extension" "emacs"
  (assq-ref (car (matches "emacs-pgtk" #t)) 'name))
(test-equal "role is not a package" '() (matches "editor" #t))
(test-equal "alternative has no service" #() (field "vim" 'services))
(test-equal "alternative has no shortcuts" #() (field "vim" 'uses))
(test-equal "generated file" "niri" (field "~/.config/niri/config.kdl" 'name))
(test-equal "absolute config ownership" "emacs" (field "/home/ada/.config/emacs/init.el" 'name))
(test-assert "mode effect" (member "quiet/mako" (vector->list (field "gaming" 'effects))))
(test-assert "class methods"
  (member "machine-kernel" (vector->list (field "<machine>" 'methods))))
(test-assert "question help" (string? (field "component-uses" 'doc)))
(test-equal "unknown topic" '() (matches "no-such-choice"))
(test-assert "all machines have readable descriptions"
  (every (lambda (m)
           (let ((data (explanation-index (car (machine-users m)) m)))
             (and (equal? data (call-with-input-string (object->string data) read))
                  (string? (scm->json-string data)))))
         machines))

(test-equal "terminal editor" "vim" (assoc-ref (desktop-environment vi) "EDITOR"))
(test-equal "Emacs graphical frame" "sh ~/.config/dots/emacs/emacsclient -c -n" (desktop-editor-launch d))
(test-equal "Vim via Alacritty" "alacritty -e vim" (desktop-editor-launch vi))
(test-equal "Vim via WezTerm" "wezterm start -- vim" (open-editor vim wezterm))
(test-assert "no bare Vim" (not (open-editor vim #f)))
(test-assert "Niri graphical editor"
  (string-contains (content vi "niri/config.kdl") "spawn-sh \"alacritty -e vim\""))
(test-assert "alternative keeps files"
  (let ((alt (user #:name "ada" #:desktop vi #:dots assets)))
    (assoc "emacs/init.el" (append-map third (user-file-plans alt machine)))))
(test-assert "alternative keeps its package"
  (member (@ (gnu packages emacs) emacs-pgtk) (desktop-packages vi)))
(test-assert "alternative has no daemon" (not (memq 'emacs-daemon (services vi))))
(test-assert "primary has daemon" (memq 'emacs-daemon (services d)))
(test-assert "no restart for alternative"
  (not (member "sh ~/.config/dots/emacs-session" (desktop-autostarts vi))))
(test-assert "no alternative Eww broker"
  (or (eq? 'eww (component-name (desktop-bar d)))
      (not (memq 'home-eww-broker (services d)))))
(test-assert "explicit alternative" (memq emacs (desktop-alternatives vi)))
(test-equal "default startup delegates" "mako" (session-start niri mako d))
(define other (desktop-for-session d (find (lambda (c) (eq? 'sway (component-name c)))
                                           (desktop-compositors d))))
(test-assert "Niri identifies itself when secondary"
  (string-contains (content other "niri/config.kdl") "XDG_CURRENT_DESKTOP=niri"))
(test-assert "Niri reload when secondary"
  (string-contains (content other "niri/config.kdl") "niri msg action load-config-file"))
(test-eq "source unchanged" niri (desktop-compositor d))
(test-assert "all questions documented"
  (every (lambda (q) (string? (assq-ref q 'doc))) (vector->list (generic-report #f))))
(test-assert "rendered reference" (string-contains (reference-markdown machines)
                                                   "primary | alternatives"))
(test-equal "MCP explains editor dispatch" #("<vim>" "<terminal>")
  (assq-ref (vector-ref (assq-ref (component-report machines "laptop" "ada" "vim" #f)
                      'open-editor) 0) 'on))

(for-each
 (lambda (m)
   (let ((u (car (machine-users m))))
     (test-assert (machine-host-name m) (home-environment? (user->home u m)))))
 machines)
(test-end "desktop")
(exit (zero? (test-runner-fail-count runner)))
