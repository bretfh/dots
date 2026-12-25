;;; harbor-connect.el --- Connect to a running Harbor  -*- lexical-binding: t; -*-

(require 'sly)

(defun harbor--sly-connection-info (original connection info)
  "Keep SLY-ASDF from reloading dependencies in a running desktop."
  ;; SLY sends connection-info asynchronously, after sly-connect returns.
  ;; Filter the server modules only while initializing this connection.
  (if (process-get connection 'harbor)
      (let ((sly-required-modules
             (cl-remove 'slynk-asdf sly-required-modules :key #'car)))
        (funcall original connection info))
    (funcall original connection info)))

(advice-add 'sly-set-connection-info :around #'harbor--sly-connection-info)

;;;###autoload
(defun harbor-connect (&optional port)
  "Open a SLY REPL in Harbor on localhost, skipping SLY-ASDF for this connection."
  (interactive)
  (let ((connection (sly-net-connect "127.0.0.1" (or port 4005))))
    (process-put connection 'harbor t)
    (sly-setup-connection connection)))

(provide 'harbor-connect)
