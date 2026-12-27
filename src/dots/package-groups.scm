;;; Named package requests for a desktop, a login or a whole machine.
;;; Resolve only selected groups, using the site's Guix channels.
(define-module (dots package-groups)
  #:use-module (srfi srfi-1)
  #:use-module ((gnu packages) #:select (specifications->packages))
  #:use-module (dots packages databases litestream)
  #:use-module (dots packages sysutils opentofu)
  #:use-module (dots packages x11-fonts maple-font)
  #:export (package-group group-packages resolve-packages
            daily-tools desktop-tools desktop-fonts programming-fonts
            build-tools rust-tools clojure-extras infrastructure-tools
            media-tools game-development emulation-tools))

(define (package-group name packages)
  "Label a list of Guix packages and specifications for dots why."
  (unless (and (symbol? name) (list? packages)) (error "invalid package group" name))
  (cons name packages))

(define (resolve-packages packages)
  "Resolve specifications and coalesce equivalent requests for the default output."
  (delete-duplicates
   (map (lambda (p)
          (if (and (pair? p) (equal? (cdr p) '("out"))) (car p) p))
        (append (remove string? packages)
                (specifications->packages (filter string? packages))))))

(define (group-packages groups)
  "Return the Guix packages and outputs selected by GROUPS."
  (unless (and (list? groups)
               (every (lambda (g) (and (pair? g) (symbol? (car g)) (list? (cdr g)))) groups))
    (error "expected a list of package groups" groups))
  (resolve-packages (append-map cdr groups)))

;; Guix System already includes coreutils, xz, wget, man-db and Guile.
(define daily-tools
  (package-group 'daily-tools
    '("htop" "tmux" "curl" "unzip" "zip" "git" "git-lfs" "ripgrep" "fd" "jq")))

(define desktop-tools
  (package-group 'desktop-tools '("pavucontrol" "gammastep" "mpv" "imagemagick")))

(define desktop-fonts
  (package-group 'desktop-fonts '("font-liberation" "font-dejavu" "font-google-noto")))

(define programming-fonts
  (package-group 'programming-fonts
    (list font-maple-mono-nf "font-spleen" "font-fira-code" "font-jetbrains-mono" "font-terminus")))

(define build-tools
  (package-group 'build-tools
    '("make" "pkg-config" "gdb" "automake" "autoconf" "ncurses" "zlib" "python" "perl")))

(define rust-tools
  (package-group 'rust-tools '("rust" "rust:cargo" "rust-analyzer")))

(define clojure-extras
  (package-group 'clojure-extras '("clj-kondo" "clojure-lsp" "leiningen")))

(define infrastructure-tools
  (package-group 'infrastructure-tools (list opentofu litestream "mkcert" "github-cli" "awscli")))

(define media-tools
  (package-group 'media-tools '("vlc" "gimp")))

(define game-development
  (package-group 'game-development '("godot" "tiled")))

(define emulation-tools
  (package-group 'emulation-tools
    '("mupen64plus-ui-console" "mupen64plus-core" "mupen64plus-audio-sdl"
      "mupen64plus-input-sdl" "mupen64plus-video-z64" "retroarch-assets"
      "libretro-mupen64plus-nx" "retroarch")))
