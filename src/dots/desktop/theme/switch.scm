(define-module (dots desktop theme switch)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (guix gexp)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module (dots component)
  #:use-module (dots desktop)
  #:use-module (dots component shell base)
  #:use-module (dots desktop theme base)
  #:export (switchable-config-files theme-switch-services))

;; Theme variants keep the same session choices and declaration sources.
(define (variants d)
  (delete-duplicates
   (cons (cons (desktop-theme d) d)
         (map (lambda (t) (cons t (desktop-with-theme d t)))
              (desktop-themes d)))
   (lambda (a b) (eq? (theme-name (car a)) (theme-name (car b))))))

(define (theme-label t) (symbol->string (theme-name t)))

(define (themes-dir home) (string-append home "/.local/share/dots/themes"))
(define (state-link home) (string-append home "/.local/state/dots/theme"))

(define (same-file? a b)
  (cond ((and (plain-file? a) (plain-file? b))
         (equal? (plain-file-content a) (plain-file-content b)))
        ((and (local-file? a) (local-file? b))
         (string=? (local-file-absolute-file-name a) (local-file-absolute-file-name b)))
        ((and (file-append? a) (file-append? b))
         (and (same-file? (file-append-base a) (file-append-base b))
              (equal? (file-append-suffix a) (file-append-suffix b))))
        (else (equal? a b))))

(define (by-path vs)
  (let ((per-theme (map (match-lambda
                          ((t . d) (cons t (desktop-config-files d))))
                        vs)))
    (map (lambda (path)
           (cons path
                 (filter-map (match-lambda
                               ((t . entries)
                                (let ((e (assoc path entries)))
                                  (and e (cons t (cadr e))))))
                             per-theme)))
         (delete-duplicates (append-map (lambda (p) (map car (cdr p))) per-theme)))))

(define (themed? files)
  (match files
    (((_ . first) . rest) (not (every (lambda (f) (same-file? first (cdr f))) rest)))))

(define (link-to target)
  (computed-file (string-append (basename target) "-themed")
                 #~(symlink #$target #$output)))

(define (switchable-config-files d home)
  (let ((vs (variants d)))
    (if (null? (cdr vs))
        (desktop-config-files d)
        (map (match-lambda
               ((path . files)
                (if (themed? files)
                    (list path (link-to (string-append (state-link home) "/" path)))
                    (list path (cdar files)))))
             (by-path vs)))))

(define (retint-script d)
  (define (commands view)
    (string-concatenate
     (filter-map (lambda (c)
                   (let ((cmd (component-retint c view)))
                     (and cmd (string-append "( " cmd " ) || true\n"))))
                 (desktop-primaries view))))
  (let ((sessions (desktop-compositors d)))
    (shell-script
     "retint"
     (if (or (null? sessions) (null? (cdr sessions)))
         (commands d)
         (string-append
          "case :$(printf '%s' \"$XDG_CURRENT_DESKTOP\" | tr '[:upper:]' '[:lower:]'): in\n"
          (string-concatenate
           (map (lambda (s)
                  (string-append "*:" (shell-word (string-downcase (component-xdg-name s))) ":*)\n"
                                 (commands (desktop-for-session d s)) ";;\n"))
                sessions))
          "esac\n")))))

(define (theme-tree vs)
  (let ((paths (filter-map (match-lambda
                             ((path . files) (and (themed? files) path)))
                           (by-path vs))))
    (map (match-lambda
           ((t . d)
            (list (string-append ".local/share/dots/themes/" (theme-label t))
                  (file-union (string-append "dots-theme-" (theme-label t))
                              (cons (list "retint" (retint-script d))
                                    (filter-map (lambda (e)
                                                  (and (member (car e) paths)
                                                       (list (car e) (cadr e))))
                                                (desktop-config-files d)))))))
         vs)))

(define (switch-script)
  (shell-script "dots-theme" "\
themes=\"$HOME/.local/share/dots/themes\"
state=\"$HOME/.local/state/dots/theme\"
if [ $# -eq 0 ]; then
  current=$(basename \"$(readlink \"$state\")\")
  for t in \"$themes\"/*; do
    name=$(basename \"$t\")
    if [ \"$name\" = \"$current\" ]; then echo \"* $name\"; else echo \"  $name\"; fi
  done
  exit 0
fi
case $1 in
  ''|.|..|*/*) echo \"invalid theme name\" >&2; exit 1 ;;
esac
if [ \"$#\" -ne 1 ] || [ ! -x \"$themes/$1/retint\" ]; then
  echo \"no theme $1\" >&2
  exit 1
fi
mkdir -p \"$(dirname \"$state\")\"
ln -sfn \"$themes/$1\" \"$state\"
exec \"$state/retint\"
"))

(define (keep-or-reset home names default)
  #~(let* ((state #$(state-link home))
           (target (false-if-exception (readlink state))))
      (unless (and target (member (basename target) '#$names))
        (let make ((dir (dirname state)))
          (unless (file-exists? dir)
            (make (dirname dir))
            (mkdir dir)))
        (when (false-if-exception (lstat state))
          (delete-file state))
        (symlink (string-append #$(themes-dir home) "/" #$default) state))))

(define (theme-switch-services d home)
  (let ((vs (variants d)))
    (if (null? (cdr vs))
        '()
        (list (simple-service 'dots-themes home-files-service-type
                              (cons (list ".local/bin/dots-theme" (switch-script))
                                    (theme-tree vs)))
              (simple-service 'dots-theme-state home-activation-service-type
                              (keep-or-reset home
                                             (map (compose theme-label car) vs)
                                             (theme-label (desktop-theme d))))))))
