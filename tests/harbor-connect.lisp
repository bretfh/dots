;;; HARBOR_CONFIG for the headless connection test. The shell disables Wayland.
(in-package #:harbor/user)
(load (uiop:getenv "TEST_REGISTRY"))
;; Return from loading this file before Slynk loads its own modules.
(sb-thread:make-thread
 (lambda ()
   (handler-case
       (let* ((port (slynk:create-server :port 0 :interface "127.0.0.1" :dont-close nil))
              (command (list "timeout" "-k" "1" "14" "emacs" "-Q" "--batch"
                             "-L" (uiop:getenv "TEST_SLY")
                             "-L" (uiop:getenv "TEST_SLY_ASDF")
                             "--eval" (format nil "(setq harbor-test-port ~d)" port)
                             "--load" (uiop:getenv "TEST_CLIENT"))))
         (uiop:run-program command :output *standard-output* :error-output *error-output*)
         ;; This disposable image has no Wayland loop. Skip the saved image's
         ;; normal shutdown hooks once batch Emacs has completed.
         (sb-ext:exit :code 0 :abort t))
     (error (condition)
       (format *error-output* "Connection test failed: ~a~%" condition)
       (sb-ext:exit :code 1 :abort t)))))
