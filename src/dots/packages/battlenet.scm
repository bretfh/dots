(define-module (dots packages battlenet)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system copy)
  #:use-module (guix build-system trivial)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages sdl)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages vulkan)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xorg)
  #:use-module (nonguix multiarch-container)
  #:use-module (nongnu packages game-client)
  #:use-module ((nonguix licenses) #:prefix license:)
  #:export (ge-proton proton-libs battlenet))

(define ge-proton
  (package
    (name "ge-proton")
    (version "11-12")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/"
             "GE-Proton" version "/GE-Proton" version "-x86_64.tar.gz"))
       (sha256
        (base32 "0w2xmzbjk457drsyy8xa0z37qqass4z0vbn3gkxvngbw86g1b585"))))
    (build-system copy-build-system)
    (arguments
     (list #:install-plan #~'(("." "share/ge-proton"))
           #:validate-runpath? #f
           #:strip-binaries? #f
           #:patch-shebangs? #f))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/GloriousEggroll/proton-ge-custom")
    (synopsis "Proton with extra game fixes")
    (description "GloriousEggroll's Proton build.")
    (license (license:nonfree "https://github.com/GloriousEggroll/proton-ge-custom"))))

(define battlenet-setup
  (origin
    (method url-fetch)
    (uri "https://downloader.battle.net/download/getInstaller?os=win&installer=Battle.net-Setup.exe")
    (file-name "Battle.net-Setup.exe")
    (sha256
     (base32 "1imyhn9l9jaw6w1ss52rxzvsd86172zh3ilcnqdcpkn0hqh3lr7l"))))

(define battlenet-run
  (package
    (name "battlenet-run")
    (version (package-version ge-proton))
    (source #f)
    (build-system trivial-build-system)
    (arguments
     (list
      #:modules '((guix build utils))
      #:builder
      #~(begin
          (use-modules (guix build utils))
          (let ((bin (string-append #$output "/bin"))
                (apps (string-append #$output "/share/applications")))
            (mkdir-p bin)
            (mkdir-p apps)
            (call-with-output-file (string-append bin "/battlenet")
              (lambda (port)
                (format port "#!/bin/bash
proton=~a/share/ge-proton/proton
setup=~a
pfx=\"$HOME/Games/battlenet\"
bnet=\"$pfx/pfx/drive_c/Program Files (x86)/Battle.net\"
agent=\"$pfx/pfx/drive_c/ProgramData/Battle.net/Agent/Agent.exe\"
door=\"/tmp/battlenet-$(id -u)\"
log=\"$pfx/battlenet.log\"
want=\"${1:-open}\"

if [ -p \"$door\" ] && timeout 2 sh -c 'printf \"%s\\n\" \"$1\" > \"$2\"' _ \"$want\" \"$door\"; then
  exit 0
fi

mkdir -p \"$pfx\"
[ -f \"$log\" ] && mv -f \"$log\" \"$log.1\"
exec >\"$log\" 2>&1
date

export STEAM_COMPAT_DATA_PATH=\"$pfx\"
export STEAM_COMPAT_CLIENT_INSTALL_PATH=\"$HOME/.local/share/Steam\"
export WINEPREFIX=\"$pfx/pfx\"
export WINE_SIMULATE_WRITECOPY=1
export PROTON_USE_XALIA=0
export PROTON_NO_NTSYNC=1

run () { python3 \"$proton\" run \"$@\"; }
answer () {
  case \"$1\" in
    battlenet:*|blizzard:*) run \"$bnet/Battle.net.exe\" \"--uri=$1\" ;;
    *) run \"$bnet/Battle.net Launcher.exe\" ;;
  esac
}

rm -f \"$door\"
mkfifo -m 600 \"$door\"
exec 3<>\"$door\"
trap 'rm -f \"$door\"' EXIT

[ -e \"$bnet/Battle.net Launcher.exe\" ] || run \"$setup\"
if [ -e \"$agent\" ]; then
  run \"$agent\" &
  sleep 3
fi
answer \"$want\"

\"${proton%/proton}/files/bin/wineserver\" -w &
server=$!
while kill -0 \"$server\" 2>/dev/null; do
  if read -r -t 5 -u 3 line; then
    echo \"asked: ${line%%:*}\"
    answer \"$line\" &
  fi
done
"
                        #$ge-proton #$battlenet-setup)))
            (chmod (string-append bin "/battlenet") #o755)
            (call-with-output-file (string-append apps "/battlenet.desktop")
              (lambda (port)
                (display "[Desktop Entry]
Type=Application
Name=Battle.net
Exec=battlenet %u
Terminal=false
Categories=Game;
MimeType=x-scheme-handler/battlenet;x-scheme-handler/blizzard;
" port)))))))
    (home-page "https://battle.net")
    (synopsis "Battle.net under GE-Proton")
    (description "Runs Blizzard's Battle.net in a Wine prefix under GE-Proton.")
    (license (license:nonfree "https://www.blizzard.com/legal"))))

(define proton-libs
  `(("vulkan-loader" ,vulkan-loader)
    ("libx11" ,libx11)
    ("libxext" ,libxext)
    ("libxcursor" ,libxcursor)
    ("libxi" ,libxi)
    ("libxrandr" ,libxrandr)
    ("libxrender" ,libxrender)
    ("libxcomposite" ,libxcomposite)
    ("libxfixes" ,libxfixes)
    ("libxinerama" ,libxinerama)
    ("libxxf86vm" ,libxxf86vm)
    ("libxkbcommon" ,libxkbcommon)
    ("gnutls" ,gnutls)
    ("sdl2" ,sdl2)
    ("dbus" ,dbus)))

(define battlenet
  (nonguix-container->package
   (nonguix-container
    (inherit (steam-container-for mesa))
    (name "battlenet")
    (packages (append proton-libs (ngc-packages (steam-container-for mesa))))
    (wrap-package battlenet-run)
    (run "/bin/battlenet")
    (link-files '("share"))
    (description "Battle.net in a Guix FHS container under GE-Proton, with
its prefix in @file{$HOME/.local/share/guix-sandbox-home/Games/battlenet}."))))
