(define-module (dots profile)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (gnu packages)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (dots core)
  #:use-module (dots desktop)
  #:use-module (dots shell)
  #:export (profile profile? profile-name profile-traits profile-remaps
            remap remap? remap-name remap-vendor remap-product remap-device remap-keys
            profile-services profile-udev-rules))

(define-record-type* <profile> profile make-profile
  profile?
  (name   profile-name)
  (traits profile-traits (default '()))
  (remaps profile-remaps (default '())))

(define-record-type* <remap> remap make-remap
  remap?
  (name    remap-name)
  (vendor  remap-vendor)
  (product remap-product)
  (device  remap-device)
  (keys    remap-keys))

(define (label x) (if (symbol? x) (symbol->string x) x))

(define (remap-service-name r)
  (string->symbol (string-append "remap-" (label (remap-name r)))))

(define (kanata-config r)
  (plain-file (string-append "kanata-" (label (remap-name r)) ".kbd")
              (format #f "(defcfg~%  linux-dev ~a~%  process-unmapped-keys no)~%~%(defsrc~{ ~a~})~%~%(deflayer ~a~{ ~a~})~%"
                      (remap-device r)
                      (map (compose label car) (remap-keys r))
                      (label (remap-name r))
                      (map (compose label cdr) (remap-keys r)))))

(define (remap-shepherd-service r)
  (shepherd-service
   (provision (list (remap-service-name r)))
   (documentation (string-append "kanata for " (label (remap-name r))))
   (auto-start? #f)
   (start #~(make-forkexec-constructor
             (list #$(file-append (specification->package "kanata") "/bin/kanata")
                   "--cfg" #$(kanata-config r))
             #:log-file (string-append (or (getenv "XDG_STATE_HOME")
                                           (string-append (getenv "HOME") "/.local/state"))
                                       "/" #$(symbol->string (remap-service-name r)) ".log")))
   (stop #~(make-kill-destructor))))

(define (all-remaps d)
  (delete-duplicates (append-map profile-remaps (desktop-profiles d))
                     (lambda (a b) (eq? (remap-name a) (remap-name b)))))

(define (trait-commands p d)
  (append-map (lambda (trait)
                (filter-map (lambda (c) (component-trait c trait d))
                            (desktop-primaries d)))
              (profile-traits p)))

(define (script name lines)
  (shell-script name
                (string-concatenate
                 (map (lambda (l) (string-append "( " l " ) || true\n")) lines))))

(define (profile-dir p d)
  (let ((traits (trait-commands p d))
        (herd (lambda (verb)
                (map (lambda (r) (string-append "herd " verb " "
                                                (symbol->string (remap-service-name r))))
                     (profile-remaps p)))))
    (file-union (string-append "dots-profile-" (label (profile-name p)))
                `(("enter" ,(script "enter" (append (map first traits) (herd "start"))))
                  ("leave" ,(script "leave" (append (herd "stop") (reverse (map second traits)))))))))

(define (switch-script)
  (shell-script "dots-profile" "\
profiles=\"$HOME/.local/share/dots/profiles\"
state=\"$HOME/.local/state/dots/profile\"
current=$(basename \"$(readlink \"$state\" 2>/dev/null)\" 2>/dev/null)
if [ $# -eq 0 ]; then
  for p in \"$profiles\"/*; do
    name=$(basename \"$p\")
    if [ \"$name\" = \"$current\" ]; then echo \"* $name\"; else echo \"  $name\"; fi
  done
  exit 0
fi
mkdir -p \"$(dirname \"$state\")\"
if [ \"$1\" = --login ]; then
  ln -sfn \"$profiles/default\" \"$state\"
  exit 0
fi
if [ ! -d \"$profiles/$1\" ]; then
  echo \"no profile $1\" >&2
  exit 1
fi
[ \"$1\" = \"$current\" ] && exit 0
[ -x \"$state/leave\" ] && \"$state/leave\"
ln -sfn \"$profiles/$1\" \"$state\"
exec \"$state/enter\"
"))

(define (profile-services d home)
  (if (null? (desktop-profiles d))
      '()
      (list (simple-service 'dots-profiles home-files-service-type
                            (cons* (list ".local/bin/dots-profile" (switch-script))
                                   (list ".local/share/dots/profiles/default"
                                         (profile-dir (profile (name 'default)) d))
                                   (map (lambda (p)
                                          (list (string-append ".local/share/dots/profiles/"
                                                               (label (profile-name p)))
                                                (profile-dir p d)))
                                        (desktop-profiles d))))
            (simple-service 'dots-remaps home-shepherd-service-type
                            (map remap-shepherd-service (all-remaps d))))))

(define (profile-udev-rules d)
  (let ((remaps (all-remaps d)))
    (if (null? remaps)
        '()
        (cons "KERNEL==\"uinput\", SUBSYSTEM==\"misc\", OPTIONS+=\"static_node=uinput\", TAG+=\"uaccess\"\n"
              (map (lambda (r)
                     (format #f "SUBSYSTEM==\"input\", ATTRS{idVendor}==\"~a\", ATTRS{idProduct}==\"~a\", TAG+=\"uaccess\"\n"
                             (remap-vendor r) (remap-product r)))
                   remaps)))))
