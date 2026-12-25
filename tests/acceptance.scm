;;; Exercise an explicitly supplied site and its selected desktop.
(use-modules (dots) (dots tools inspect) (dots tools commands) (dots desktop)
             (dots component) (gnu services) (gnu home) (gnu system)
             (guix gexp) (srfi srfi-1) (srfi srfi-64) (json))

(unless (getenv "DOTS_SITE") (error "set DOTS_SITE to the site under test"))
(define inventory (load-site))
(define m (select-machine inventory))
(define u (and (pair? (machine-users m)) (select-user inventory)))
(define d (and u (user-desktop u m)))
(define vi (and d (desktop (inherit d) (editor vim emacs))))
(define index (if u (explanation-index u m) (machine-index m)))
(define (field name key)
  (assq-ref (vector-ref (assq-ref (explain-report index name) 'matches) 0) key))

(define (files d) (desktop-config-files d))
(define (content d path)
  (plain-file-content (cadr (assoc path (files d)))))
(define (services d)
  (map (compose service-type-name service-kind) (desktop-services d)))
(define (named cs name)
  (find (lambda (c) (eq? name (component-name c))) cs))

(test-begin "acceptance")
(define runner (test-runner-current))
(for-each
 (lambda (host)
   (let ((name (machine-host-name host)))
     ;; Home-only machines receive a test OS. Other machines use theirs.
     (test-assert name
       (operating-system?
        (site-vm inventory #:host name
                 #:user (and (pair? (machine-users host))
                             (user-name (car (machine-users host)))))))
     (test-assert (string-append name " system index")
       (string? (scm->json-string (machine-index host))))
     (for-each
      (lambda (account)
        (test-assert (string-append name "/" (user-name account))
          (and (home-environment?
                (select-home inventory #:host name #:user (user-name account)))
               (string? (scm->json-string (explanation-index account host))))))
      (machine-users host))))
 (site-machines inventory))

(when (and d (named (desktop-bars d) 'eww))
  (test-assert "Eww graphical editor"
    (string-contains (content vi "eww/eww.yuck") "(defvar cmd-editor \"alacritty -e vim\")"))
  (test-assert "Eww doesn't append Emacs flags"
    (not (string-contains (content vi "eww/eww.yuck") "${cmd-editor} -n"))))

(define harbor (and d (named (desktop-compositors d) 'harbor)))
(when harbor
  (test-assert "Harbor owns its inputs"
    (procedure? (component-inputs harbor)))
  (let ((standalone (desktop (theme (desktop-theme d)) (session harbor))))
    (test-assert "Harbor provides the desk itself"
      (every (lambda (role) (eq? harbor (desktop-provider standalone role)))
             '(bar picker wallpaper lock idler)))
    (test-equal "Harbor alone installs its executable once" 1
      (count (lambda (s) (eq? s 'home-harbor)) (services standalone)))
    (test-equal "full session and bar share one installation" 1
      (count (lambda (s) (eq? s 'home-harbor)) (services d)))
    (test-assert "Harbor only needs its own desk"
      (and (string-contains (content standalone "harbor/session.lisp") "(load-desk)")
           (not (assoc "harbor/commands.lisp" (files standalone)))
           (not (assoc "harbor/mako" (files standalone)))))
    (test-assert "Harbor does not start the other session's helpers"
      (not (any (lambda (name) (string-contains (content d "harbor/autostart") name))
                '("swayidle" "swaybg" "waybar" "gtklock" "fuzzel" "harbor &"))))
    (test-assert "role help names integrated providers"
      (member "harbor" (vector->list (field "picker" 'built-in))))))
(when harbor
  (test-equal "only one Harbor help file with both components" 1
    (count (lambda (f) (string=? (car f) "harbor/help.lisp")) (files d)))
  (test-assert "Harbor help works without a separate bar"
    (assoc "harbor/help.lisp" (files (desktop (inherit d) (bar)))))

  (test-assert "Harbor reads the selected editor and terminal"
    (string-contains (content (desktop (inherit vi) (terminals (list wezterm)))
                              "harbor/commands.lisp") "wezterm start -- vim"))
  (test-assert "Harbor handles the bar" (not (session-start harbor (desktop-bar d) d)))
  (test-assert "Harbor handles idle" (not (session-start harbor (desktop-idler d) d)))
  (test-assert "Harbor handles wallpaper" (not (session-start harbor (desktop-wallpaper d) d)))
  (test-assert "Harbor uses its own Mako settings"
    (string-contains (content d "harbor/autostart") "/harbor/mako"))
  (test-assert "Harbor bar stays installed when demoted"
    (memq 'home-harbor (services (desktop (inherit d) (bars (reverse (desktop-bars d))))))))

(test-end "acceptance")
(exit (zero? (test-runner-fail-count runner)))
