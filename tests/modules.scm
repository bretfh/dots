;;; Catch stale imports, missing files and accidental channel dependencies.
(use-modules (guix build utils))
(define files (find-files "src" "\\.scm$"))
(unless (pair? files) (error "no modules found under src/"))
(for-each
 (lambda (file)
   (let ((name (substring file 4 (- (string-length file) 4))))
     (resolve-interface (map string->symbol (string-split name #\/)))))
 files)
(format #t "Loaded ~a modules.~%" (length files))
