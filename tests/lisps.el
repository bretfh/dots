;;; lisps.el --- Exercise the default editor in an empty Home -*- lexical-binding: t; -*-

(require 'cl-lib)
(dolist (command '(run-guile sly dots-clojure cider-jack-in-clj))
  (cl-assert (commandp command)))
(with-current-buffer (dots-welcome-buffer)
  (dolist (name '("Guile" "Common Lisp" "Clojure"))
    (search-forward name)
    (cl-assert (button-at (1- (point))))))

(run-guile)
(cl-assert (equal 42 (geiser-eval--send/result '(:eval (:scm "(+ 20 22)")))))
(message "Geiser evaluated Guile")

(sly)
(with-timeout (45 (error "SLY did not connect to SBCL"))
  (while (not (sly-connected-p)) (accept-process-output nil 0.1)))
(cl-assert (string-prefix-p "42" (sly-eval '(slynk:interactive-eval "(+ 20 22)"))))
(message "SLY evaluated Common Lisp")

(dots-clojure)
(comint-send-string (get-buffer-process (current-buffer)) "(+ 20 22)\n")
(with-timeout (45 (error "No Clojure result in %s" (buffer-string)))
  (while (not (string-match-p "user=> 42" (buffer-string)))
    (accept-process-output nil 0.1)))
(require 'cider)
(message "Clojure evaluated locally and CIDER loaded")
