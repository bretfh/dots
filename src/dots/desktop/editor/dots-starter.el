;;; dots-starter.el --- A small first Emacs session -*- lexical-binding: t; -*-

(require 'which-key)
(require 'saveplace)
(require 'savehist)
(which-key-mode 1)
(savehist-mode 1)
(save-place-mode 1)
(show-paren-mode 1)
(add-hook 'prog-mode-hook #'electric-pair-local-mode)

;; Guix installs the editor packages and runtimes together. Keep startup
;; lazy and leave a user's own init entirely in control.
(setq inferior-lisp-program "sbcl")

(defun dots-clojure ()
  "Open a local Clojure REPL without resolving dependencies from Maven.
For a project with its own dependencies, use M-x cider-jack-in-clj."
  (interactive)
  (require 'comint)
  (let* ((cli (or (executable-find "clojure") (user-error "Missing Clojure CLI")))
         (jar (expand-file-name "../share/java/clojure.jar" (file-name-directory cli))))
    (unless (file-readable-p jar) (user-error "Missing Guix Clojure jar in %s" jar))
    (pop-to-buffer (make-comint "Clojure" cli nil "-Scp" jar "-M" "-r"))))

(defun dots-welcome ()
  "Show a few starting points and their ordinary Emacs key bindings."
  (interactive)
  (switch-to-buffer (dots-welcome-buffer)))

(defun dots-welcome-buffer ()
  "Return the welcome buffer."
  (require 'project)
  (require 'org)
  (with-current-buffer (get-buffer-create "*Welcome to Dots*")
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert "\n  " (propertize "Welcome to Emacs" 'face 'variable-pitch)
              "\n\n  Select a link with RET, or try the keys on the right.\n\n")
      (dolist (row '(("Learn Emacs" help-with-tutorial)
                     ("Open a file" find-file)
                     ("Create a new buffer" switch-to-buffer)
                     ("Visit a project" project-switch-project)
                     ("Read the Org manual" org-info)
                     ("Describe a key" describe-key)
                     ("Find a command" execute-extended-command)))
        (let ((command (cadr row)))
          (insert "  ")
          (insert-text-button (car row) 'follow-link t
                              'action (lambda (_) (call-interactively command)))
          (indent-to 30)
          (insert (substitute-command-keys (format "\\[%s]" command)) "\n")))
      (when (and (executable-find "sbcl") (locate-library "sly"))
        (insert "\n  Try a Lisp REPL\n\n")
        (dolist (row '(("Guile" run-guile) ("Common Lisp" sly) ("Clojure" dots-clojure)))
          (let ((command (cadr row)))
            (insert "  ")
            (insert-text-button (car row) 'follow-link t
                                'action (lambda (_) (call-interactively command)))
            (indent-to 30)
            (insert (format "M-x %s\n" command)))))
      (insert "\n  Save your file with C-x C-s.  C-g cancels a command.  Type q to close this page.\n")
      (goto-char (point-min))
      (special-mode))
    (current-buffer)))

;; Set the choice after loading default.el, once startup options are known.
(defun dots-first-buffer ()
  "Keep command-line files and client buffers in charge of startup."
  (when (and (not noninteractive) (not (daemonp))
             (seq-every-p (lambda (arg) (member arg '("-nw" "--no-window-system")))
                          (cdr command-line-args)))
    (setq initial-buffer-choice #'dots-welcome-buffer)))

(add-hook 'after-init-hook #'dots-first-buffer)
