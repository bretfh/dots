(define-module (dots packages games battlenet)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system copy)
  #:use-module (guix build-system trivial)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages sdl)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages vulkan)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xorg)
  #:use-module (dots packages emulators proton)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (gnu packages compression)
  #:use-module (dots build channels)
  #:export (wow-addon wow-addon-folders))

(define battlenet-setup
  (origin
    (method url-fetch)
    (uri "https://downloader.battle.net/download/getInstaller?os=win&installer=Battle.net-Setup.exe")
    (file-name "Battle.net-Setup.exe")
    (sha256
     (base32 "1imyhn9l9jaw6w1ss52rxzvsd86172zh3ilcnqdcpkn0hqh3lr7l"))))

(define battlenet-run
  (and (nonguix-available?)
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
         (license ((@ (nonguix licenses) nonfree) "https://www.blizzard.com/legal")))))

(define-public battlenet
  (and (nonguix-available?)
       (proton-container "battlenet" battlenet-run
         "Battle.net in a Guix FHS container under GE-Proton, with
its prefix in @file{$HOME/.local/share/guix-sandbox-home/Games/battlenet}.")))

(define* (wow-addon name version url file-name hash folders
                    #:key home-page synopsis license)
  (package
    (name name)
    (version version)
    (source (origin
              (method url-fetch)
              (uri url)
              (file-name file-name)
              (sha256 (base32 hash))))
    (build-system copy-build-system)
    (arguments
     (list
      #:install-plan
      #~(quote #$(map (lambda (f) (list f "share/wow/addons/")) folders))
      #:phases
      #~(modify-phases %standard-phases
          (replace 'unpack
            (lambda* (#:key source #:allow-other-keys)
              (invoke "unzip" "-q" source))))))
    (native-inputs (list unzip))
    (properties `((wow-addon-folders . ,folders)))
    (home-page home-page)
    (synopsis synopsis)
    (description synopsis)
    (license license)))

(define (wow-addon-folders p)
  (assq-ref (package-properties p) 'wow-addon-folders))

(define (questie-bundle-addon name folder home-page synopsis)
  (wow-addon name "12.20.0+1.1.14"
             "https://github.com/Questie/Questie/releases/download/bundle/v12.20.0%2Bv1.1.14/Questie-v12.20.0%2Bv1.1.14.zip"
             "Questie-v12.20.0+v1.1.14.zip"
             "1c5dc7rh4p5zbvl9pph8316m393vr73m0mm3frsram0j326ja18c"
             (list folder)
             #:home-page home-page
             #:synopsis synopsis
             #:license license:gpl3))

(define-public wow-questie
  (questie-bundle-addon "wow-questie" "Questie" "https://github.com/Questie/Questie"
                        "Quest helper for Classic and Forever: quest givers, objectives and turn-ins on the map"))

(define-public wow-questie-trace
  (questie-bundle-addon "wow-questie-trace" "QuestieTrace" "https://github.com/Questie/QuestieTrace"
                        "Records quest events and API results for QuestieDB corrections"))

(define-public wow-questie-db-forever
  (wow-addon "wow-questie-db-forever" "1.1.14"
             "https://github.com/Questie/QuestieDB/releases/download/v1.1.14/QuestieDB-1.1.14-Forever.zip"
             "QuestieDB-1.1.14-Forever.zip"
             "0spdpw47q1zyfb97fb1kwrk3l6hpjw0d499a5hjkivwras4p847r"
             '("QuestieDB")
             #:home-page "https://github.com/Questie/QuestieDB"
             #:synopsis "Quest, NPC, object and item data for Questie, Forever only"
             #:license license:gpl3))

(define-public wow-rxp-guides
  (and (nonguix-available?)
       (wow-addon "wow-rxp-guides" "4.11.43"
                  "https://github.com/RestedXP/RXPGuides/releases/download/v4.11.43/RXPGuides-v4.11.43.zip"
                  "RXPGuides-v4.11.43.zip"
                  "1lggsb826dh8vsxbirwlyfq7kxdqzwsvmrkgk22l4ddqzn1agjfy"
                  '("RXPGuides")
                  #:home-page "https://github.com/RestedXP/RXPGuides"
                  #:synopsis "RestedXP leveling guides"
                  #:license ((@ (nonguix licenses) nonfree) "https://github.com/RestedXP/RXPGuides/blob/master/LICENSE"))))
