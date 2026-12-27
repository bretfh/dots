;;; dots-display.el --- Route PGTK frames to the requesting client  -*- lexical-binding: t; -*-

;; emacsclient sends its WAYLAND_DISPLAY with each graphical request.
;; Emacs 30 PGTK opens the first display during initialization and may
;; label it "wayland-0" regardless of the actual socket.  For later frames
;; open the requested connection explicitly, using absolute socket names
;; to avoid colliding with that alias.  Never initialize GTK on a tty.
(defun dots-emacs-client-display (args)
  (let ((display (car args))
        (runtime (getenv "XDG_RUNTIME_DIR")))
    (when (and (bound-and-true-p pgtk-initialized) display runtime
               (not (string-match-p ":" display)))
      (let ((socket (expand-file-name display runtime)))
        (unless (member socket (x-display-list))
          (x-open-connection socket))
        (setq args (cons socket (cdr args)))))
    args))

(advice-add 'server-create-window-system-frame :filter-args #'dots-emacs-client-display)
