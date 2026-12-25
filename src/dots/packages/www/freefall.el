;;; freefall.el --- Control a Freefall session from Emacs -*- lexical-binding: t; -*-

;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1"))
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:
;; M-x freefall opens the controls without connecting.  Use d for the
;; offline overlay demo or b for a real session on a synthetic desktop.
;; The Linux client handles authentication and media.  Use a clean session
;; config so saved audio, planner and action settings do not leak in.

;;; Code:

(require 'subr-x)

(defgroup freefall nil "Freefall desktop sessions." :group 'applications)

(defcustom freefall-program "freefall"
  "Path to the Skydive client from the freefall-skydive package."
  :type 'file)

(defcustom freefall-timeout 300
  "Maximum duration of a live session in seconds."
  :type 'natnum)

(defconst freefall--buffer "*Freefall*")
(defvar-local freefall--state 'idle)
(defvar-local freefall--partial "")
(defvar-local freefall--session nil)

(defvar-keymap freefall-mode-map
  "?" #'describe-mode
  "d" #'freefall-demo
  "b" #'freefall-sandbox
  "s" #'freefall-start
  "v" #'freefall-voice
  "a" #'freefall-ask
  "RET" #'freefall-ask
  "c" #'freefall-clear
  "y" #'freefall-allow
  "n" #'freefall-deny
  "x" #'freefall-stop
  "q" #'freefall-quit)

(define-derived-mode freefall-mode special-mode "Freefall"
  "Control one Freefall client.  Use \\[freefall-stop] to end the session.
\\{freefall-mode-map}"
  (setq-local header-line-format
              '(:eval (format " Freefall   %s   %s    a ask   c clear   x stop   ? help"
                              (or freefall--session "") freefall--state)))
  (setq-local truncate-lines nil)
  (visual-line-mode 1)
  (buffer-disable-undo)
  (add-hook 'kill-buffer-hook #'freefall--stop-process nil t))

;;;###autoload
(defun freefall ()
  "Open Freefall controls without starting a session."
  (interactive)
  (pop-to-buffer (get-buffer-create freefall--buffer))
  (unless (derived-mode-p 'freefall-mode)
    (freefall-mode)
    (let ((inhibit-read-only t))
      (insert (propertize "Freefall\n" 'face 'bold)
              "d  Offline overlay demo\n"
              "b  Live sandbox     s  Live desktop     v  Live desktop + mic\n"
              "a  Ask     c  Clear ink     y  Review approval     n  Deny     x  Stop\n\n"))))

(defun freefall--log (line &optional face)
  "Append LINE in FACE, preserving a reader's position."
  (let ((inhibit-read-only t)
        (follow (= (point) (point-max))))
    (save-excursion
      (goto-char (point-max))
      (insert (if face (propertize line 'face face) line) "\n"))
    (when follow (goto-char (point-max)))))

(defun freefall--line (line)
  "Handle a complete CLI output LINE in the session buffer."
  (let ((face nil))
    (unless (memq freefall--state '(stopping disconnected))
      (cond
       ((string-prefix-p "[READY] " line)
        (setq freefall--state 'ready))
       ((string-prefix-p "[DISCONNECTED]" line)
        (setq freefall--state 'disconnected))
       ((string-prefix-p "[CONFIRM] " line)
        (setq face 'warning)
        (cond
         ((string-prefix-p "[CONFIRM] Type /allow " line)
          (setq freefall--state 'confirm)
          (message "Freefall requests approval.  Review *Freefall* before answering."))
         ((or (string-prefix-p "[CONFIRM] Allowed: " line)
              (equal line "[CONFIRM] No pending confirmation."))
          (setq freefall--state 'ready))))
       ((string-prefix-p "[SKYDIVE TEXT] " line)
        (setq face 'success))))
    (freefall--log line face)
    (force-mode-line-update)))

(defun freefall--filter (process chunk)
  "Reassemble lines split across PROCESS output CHUNK boundaries."
  (when-let* ((buffer (process-buffer process))
              ((buffer-live-p buffer)))
    (with-current-buffer buffer
      (let ((lines (split-string (concat freefall--partial chunk) "\n")))
        (setq freefall--partial (car (last lines)))
        (dolist (line (butlast lines))
          (freefall--line (string-remove-suffix "\r" line)))))))

(defun freefall--sentinel (process event)
  "Handle PROCESS exit EVENT, including startup failures."
  (when-let* (((not (process-live-p process)))
              (buffer (process-buffer process))
              ((buffer-live-p buffer)))
    (with-current-buffer buffer
      (unless (string-empty-p freefall--partial)
        (freefall--log freefall--partial))
      (setq freefall--partial "" freefall--session nil freefall--state 'idle)
      (freefall--log (format "[Freefall] %s" (string-trim event)) 'shadow)
      (force-mode-line-update))))

(defun freefall--start (kind)
  "Start session KIND after explicit consent for network use."
  (freefall)
  (when (process-live-p (get-buffer-process (current-buffer)))
    (user-error "Freefall is already running"))
  (let* ((demo (eq kind 'demo))
         (sandbox (eq kind 'sandbox))
         (voice (eq kind 'voice))
         (default-directory (expand-file-name "~/"))
         (program (or (executable-find freefall-program)
                      (user-error "Install freefall-skydive or set freefall-program")))
         (args (append (list "--mode" (if sandbox "sandbox" "linux")
                             "--config" "/dev/null" (if voice "--mic" "--no-mic"))
                       (if demo '("--demo")
                         (list "--interactive" "--no-wake-word" "--timeout"
                               (number-to-string freefall-timeout))))))
    (unless demo
      (unless (yes-or-no-p
               (format "Start a metered Skydive session for up to %ds %s? "
                       freefall-timeout
                       (cond (sandbox "on a synthetic desktop, mic off")
                             (voice "sharing and controlling this desktop, mic ON")
                             (t "sharing and controlling this desktop, mic off"))))
        (user-error "Canceled")))
    (make-process :name "freefall" :buffer (current-buffer)
                  :command (cons program args) :connection-type 'pipe
                  :coding 'utf-8-unix :filter #'freefall--filter
                  :sentinel #'freefall--sentinel)
    (setq freefall--session kind freefall--partial ""
          freefall--state (if demo 'running 'starting))
    (freefall--log (format "\n[Freefall] %s" kind) 'bold)))

;;;###autoload
(defun freefall-demo ()
  "Show the offline Linux overlay demo without using an account."
  (interactive)
  (freefall--start 'demo))

;;;###autoload
(defun freefall-sandbox ()
  "Start a metered text session with a synthetic desktop and no mic."
  (interactive)
  (freefall--start 'sandbox))

;;;###autoload
(defun freefall-start ()
  "Start a live Linux desktop session with the microphone off."
  (interactive)
  (freefall--start 'desktop))

;;;###autoload
(defun freefall-voice ()
  "Start a live Linux desktop session with microphone audio."
  (interactive)
  (freefall--start 'voice))

(defun freefall--send (line &optional confirmation)
  "Send LINE only in a ready session or for a pending CONFIRMATION."
  (with-current-buffer (or (get-buffer freefall--buffer)
                           (user-error "Open M-x freefall first"))
    (let ((process (get-buffer-process (current-buffer))))
      (unless (and (process-live-p process)
                   (eq freefall--state (if confirmation 'confirm 'ready)))
        (user-error "Freefall is %s" freefall--state))
      (process-send-string process (concat line "\n"))
      (when confirmation (setq freefall--state 'waiting)))))

;;;###autoload
(defun freefall-ask (text)
  "Review and send TEXT.  An active region supplies the initial draft."
  (interactive
   (list (read-string "Ask Skydive: "
                      (when (use-region-p)
                        (replace-regexp-in-string
                         "[\r\n]+" " " (buffer-substring-no-properties
                                       (region-beginning) (region-end))))
                      t)))
  ;; One CLI line is one instruction.  The terminal also treats a bare
  ;; yes/no as a decision if a confirmation arrives while we are typing.
  ;; Match Rust's Unicode whitespace even in a source buffer whose
  ;; syntax table treats spaces differently.  Reject line separators.
  (let ((space "[ \t\u00a0\u1680\u2000-\u200a\u202f\u205f\u3000]+"))
    (setq text (string-trim text space space)))
  (when (or (string-empty-p text)
            (string-match-p "[\x00-\x08\x0a-\x1f\u0085\u2028\u2029]" text)
            (string-prefix-p "/" text)
            (member (downcase text) '("y" "n" "yes" "no")))
    (user-error "Enter one instruction.  Use Freefall controls for decisions"))
  (freefall--send text)
  (with-current-buffer freefall--buffer
    (freefall--log (concat "You: " text) 'font-lock-keyword-face)))

(defun freefall-clear ()
  "Erase overlay ink."
  (interactive)
  (freefall--send "/clear"))

(defun freefall-allow ()
  "Review and approve the current Freefall confirmation."
  (interactive)
  (freefall)
  (unless (eq freefall--state 'confirm) (user-error "No pending confirmation"))
  (goto-char (point-max))
  (when (yes-or-no-p "Allow the action shown in *Freefall*? ")
    (freefall--send "/allow" t)))

(defun freefall-deny ()
  "Reject the current Freefall confirmation."
  (interactive)
  (freefall--send "/deny" t))

(defun freefall--stop-process ()
  "Interrupt this buffer's Freefall process, even while connecting."
  (let ((process (get-buffer-process (current-buffer))))
    (when (process-live-p process)
      (setq freefall--state 'stopping)
      (interrupt-process process))))

;;;###autoload
(defun freefall-stop ()
  "Stop Freefall from any buffer."
  (interactive)
  (when-let* ((buffer (get-buffer freefall--buffer)))
    (with-current-buffer buffer (freefall--stop-process))))

(defun freefall-quit ()
  "Stop Freefall and quit its window."
  (interactive)
  (freefall-stop)
  (quit-window))

(provide 'freefall)
;;; freefall.el ends here
