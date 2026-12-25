;;; Loaded by either the standalone bar or the full Harbor session.
(in-package #:harbor/user)

;; Cards are (title category aliases lines). The first two fields are also
;; the search text. No user input is run as a shell command or Lisp form.
(defparameter *dots-cards*
  (with-open-file (in (merge-pathnames ".local/share/dots/help.sexp"
                                       (user-homedir-pathname))
                      :if-does-not-exist nil)
    (let ((*read-eval* nil))
      (when in (read in nil nil)))))

(defun dots-find (name)
  (when (and name (plusp (length name)))
    (find-if (lambda (card)
               (or (string-equal name (first card))
                   (member name (third card) :test #'string-equal)))
             *dots-cards*)))

(defun dots-short (line count)
  (if (> (length line) count)
      (concatenate 'string (subseq line 0 (1- count)) "…")
      line))

(defun dots-app-card (id title)
  (let* ((entry (dots-find id))
         (name (if (plusp (length id)) id "Unknown application")))
    (list (dots-short (format nil "~a  ~a" name (or title "")) 64)
          "Window" (list name)
          (list* (or title "") (format nil "App ID   ~a" name) ""
                 (if entry (fourth entry)
                     '("No declared program matches this window's app ID."))))))

(defun dots-window-card (window)
  (dots-app-card (window-app-id window) (window-title window)))

;; A foreign compositor can supply windows when the Windows tab opens.
(defvar *dots-window-reader* nil)

(defvar *dots-key-forms* (make-hash-table :test 'eq))

(defun dots-bind (chord action)
  "Keep the source form alongside the actual handler for live inspection."
  (global-set-key chord action)
  (setf (gethash (lookup-key chord (global-map)) *dots-key-forms*) action)
  chord)

(defun dots-key-card (chord)
  (multiple-value-bind (handler owner) (lookup-key chord)
    (let ((form (gethash handler *dots-key-forms*))
          (*package* (find-package :harbor/user)))
      (list chord "Shortcut" nil
            (append (list "Harbor binding" ""
                          (format nil "Mode   ~a" (class-name (class-of owner)))
                          (format nil "REPL   (lookup-key ~s)" chord))
                    (when form (list "" (write-to-string form :pretty nil))))))))

(defun dots-surface-card (s)
  (list (name s) "Widget" nil
        (list (if (visiblep s) "Visible Harbor surface" "Hidden Harbor surface")
              (format nil "REPL   (value (tree (surface ~s)))" (name s))
              "" "Inspect the widget tree in the running Lisp image."
              "Use (refresh) after changing a definition.")))

(defun dots-widget-card (title action topic)
  (let ((entry (dots-find topic)))
    (list title "Widget" nil
          (list* "Harbor bar" "~/.config/harbor/init.lisp" action ""
                 (when entry (fourth entry))))))

(defvar *dots-entries* nil)
(defvar *dots-inspect-bar* nil)

(defun dots-entries ()
  ;; Snapshot the mode before the prompt takes over the keyboard.
  (append (mapcar #'dots-window-card (windows))
          *dots-cards*
          (mapcar #'dots-key-card (sort (copy-list (chords-in-force)) #'string<))
          (mapcar #'dots-surface-card (surfaces))))

(defun dots-open-p () (equal (read-on) "dots-help"))

(defun dots-search-text (item)
  (format nil "~a ~a~{ ~a~}" (first item) (second item) (third item)))

(defun dots-help (&optional category focus)
  "Browse a generation and the running Harbor image without activating anything."
  (unless (and (readingp) (not (dots-open-p)))
    (unless (dots-open-p) (setf *dots-entries* (dots-entries)))
    (let ((cards (cond ((and (equal category "Window") *dots-window-reader*)
                        (funcall *dots-window-reader*))
                       (category
                        (remove-if-not (lambda (it) (equal category (second it))) *dots-entries*))
                       (t *dots-entries*))))
      (read-from "Find" (if focus (cons focus (remove focus cards)) cards)
                 :text #'dots-search-text :on "dots-help")
      (setf (surface-mode "dots-help") 'dots-reading
            (current-mode) 'dots-reading))))

(defun dots-toggle-help ()
  (if (dots-open-p) (read-cancel) (dots-help)))

(defun dots-inspectable (card-fn action)
  "While help is open, inspect a bar control instead of activating it."
  (let ((handler (harbor/graph:as-handler action)))
    (lambda ()
      (if (dots-open-p)
          (dots-help nil (funcall card-fn))
          (funcall handler)))))

;; Keep Harbor's editing and completion keys local to this prompt.
(define-mode dots-reading (harbor/read::reading))
(define-key 'dots-reading "C-h k" '(dots-help "Shortcut"))
(define-key 'dots-reading "C-h w" '(dots-help "Widget"))
(define-key 'dots-reading "C-h p" '(dots-help "Window"))
(define-key 'dots-reading "C-h h" '(dots-help))
(dots-bind "s-F1" '(dots-toggle-help))

(defun dots-lines (line)
  (if (zerop (length line)) (list "")
      (loop for start from 0 below (length line) by 53
            collect (subseq line start (min (length line) (+ start 53))))))

(defun dots-select-result (item)
  "Move within the current results without reopening or accepting the prompt."
  (let ((at (and (dots-open-p) (position item (read-candidates)))))
    (when at
      (let ((steps (- at (read-index))))
        (loop repeat (abs steps)
              do (if (minusp steps) (read-previous) (read-next)))))))

(defun dots-results ()
  (let* ((all (read-candidates))
         (at (or (read-index) 0))
         (start (max 0 (min (- (length all) 10) (- at 4)))))
    (column :class "dh-list" :spacing 3 :align :stretch
            (loop for item in (nthcdr start all)
                  for i from start repeat 10
                  collect
                  (let ((item item))
                    (button :class (list "dh-result" (when (= at i) "selected"))
                            :on-click (lambda () (dots-select-result item))
                            (label (dots-short (first item) 22))))))))

(defun dots-detail ()
  (let ((card (read-chosen)))
    (if card
        (column :class "dh-detail" :spacing 8
                (label (second card) :class "dh-muted")
                (label (dots-short (first card) 38) :class "dh-heading")
                (scroll :fixed-height 296
                        (column :spacing 2
                                (loop for line in (mapcan #'dots-lines (fourth card))
                                      collect (label line :class "dh-line")))))
        (column :class "dh-detail" :spacing 8
                (label "No matches" :class "dh-heading")
                (label "Try another name or press Ctrl+H H for all topics.")))))

(defun dots-tab (caption category)
  (button :class "dh-tab" :on-click (lambda () (dots-help category))
          (label caption)))

(defsurface dots-help (:keyboard t :layer :overlay)
  (when (dots-open-p)
    (column :class "dh" :align :stretch :spacing 12
            (row :align :center :spacing 12
                 (label "Desktop help" :class "dh-heading")
                 (gap :expand 1)
                 (dots-tab "All" nil) (dots-tab "Keys" "Shortcut")
                 (dots-tab "Widgets" "Widget") (dots-tab "Windows" "Window")
                 (button :class "dh-tab" :on-click #'read-cancel (label "Esc  ×")))
            (row :class "dh-search" :align :center :spacing 12
                 (label "Find" :class "dh-muted")
                 (let ((query (read-query)) (at (read-point)))
                   (label (if (zerop (length query))
                              "Type a program, setting or shortcut…"
                              (dots-short (format nil "~a|~a" (subseq query 0 at)
                                                  (subseq query at)) 68)))))
            (row :spacing 16 (dots-results) (dots-detail))
            (when *dots-inspect-bar*
              (label "Click a bar icon while help is open to inspect it." :class "dh-muted"))
            (label "Ctrl+H   K  keys     W  widgets     P  windows     H  all      Up/Down  browse     Esc  close"
                   :class "dh-muted"))))

;; The bar and the full desk use different palettes.
(let* ((dark (eq (active) :ef-dream))
       (paper (color (if dark :bg :paper)))
       (ink (color (if dark :fg :ink)))
       (field (color (if dark :bg-dim :inset)))
       (accent (color (if dark :bg-active :selection))))
  (style ".dh" :background-color paper :color ink :border-radius "16px"
         :font-size "14px" :padding "20px")
  (style ".dh-heading" :font-size "19px" :font-weight "bold")
  (style ".dh-muted" :font-size "13px" :color (color (if dark :fg-alt :muted)))
  (style ".dh-search" :background-color field :padding "11px 14px" :border-radius "9px")
  (style ".dh-list" :min-width "214px")
  (style ".dh-detail" :min-width "466px" :padding "8px 4px")
  (style ".dh-line" :font-family "monospace" :font-size "13px")
  (style ".dh-tab, .dh-result" :border-radius "7px" :padding "8px 10px")
  (style ".dh-tab" :background-color field)
  (style ".dh-result.selected, .dh-result:hover, .dh-tab:hover" :background-color accent))
