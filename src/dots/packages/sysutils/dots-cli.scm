;;; Canonicalizing the module path also works through Guix's channel union.
(define-module (dots packages sysutils dots-cli)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix build-system trivial)
  #:use-module (gnu packages bash)
  #:export (dots-cli))

(define (framework-source)
  (let* ((module (canonicalize-path (search-path %load-path "dots/site.scm")))
         (root (dirname (dirname (dirname module)))))
    (local-file root "dots-framework" #:recursive? #t
                #:select?
                (lambda (path stat)
                  (or (equal? path root)
                      (and (member (car (string-split
                                         (substring path (1+ (string-length root))) #\/))
                                   '("src" "mcp" "bin" "skills" "examples"))
                           (not (string-suffix? "~" path))
                           (not (string-prefix? "." (basename path)))))))))

(define-public dots-cli
  (package
    (name "dots-cli")
    (version "0.1")
    (source (framework-source))
    (build-system trivial-build-system)
    (arguments
     (list #:modules '((guix build utils))
           #:builder
           #~(begin
               (use-modules (guix build utils))
               (let ((bin (string-append #$output "/bin"))
                     (share (string-append #$output "/share")))
                 (mkdir-p bin)
                 (mkdir-p share)
                 (symlink #$(package-source this-package) (string-append share "/dots"))
                 (call-with-output-file (string-append bin "/dots")
                   (lambda (port)
                     (format port "#!~a/bin/sh~%exec guix repl -- ~a/dots/bin/dots \"$@\"~%"
                             #$bash-minimal share)))
                 (chmod (string-append bin "/dots") #o555)))))
    (home-page "https://github.com/bretfh/dots")
    (synopsis "Declare and inspect Guix sites")
    (description "Create a site from existing dotfiles, inspect its declarations
and build a Home using the Guix command in the caller's environment.")
    (license #f)))
