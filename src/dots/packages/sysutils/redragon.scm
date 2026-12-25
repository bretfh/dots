(define-module (dots packages sysutils redragon)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system trivial)
  #:use-module (dots packages emulators proton)
  #:use-module (dots build channels))

(define redragon-setup
  (origin
    (method url-fetch)
    (uri "https://cdn.shopify.com/s/files/1/0012/4957/4961/files/Redragon_M901K_Software.exe?v=1767925787")
    (file-name "Redragon_M901K_Software.exe")
    (sha256
     (base32 "1vykbwzbq1riq2ayxjw9b96drjxrmfskryk9j2zc0q7y0ih7v2hq"))))

(define redragon-run
  (and (nonguix-available?)
       (package
         (name "redragon-run")
         (version "m901k")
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
                 (call-with-output-file (string-append bin "/redragon-mouse")
                   (lambda (port)
                     (format port "#!/bin/bash
proton=~a/share/ge-proton/proton
setup=~a
pfx=\"$HOME/Games/redragon\"
log=\"$pfx/redragon.log\"

mkdir -p \"$pfx\"
[ -f \"$log\" ] && mv -f \"$log\" \"$log.1\"
exec >\"$log\" 2>&1
date

export STEAM_COMPAT_DATA_PATH=\"$pfx\"
export STEAM_COMPAT_CLIENT_INSTALL_PATH=\"$HOME/.local/share/Steam\"
export WINEPREFIX=\"$pfx/pfx\"
export PROTON_USE_XALIA=0

configurator () { find \"$pfx/pfx/drive_c\" -name RDCfg.exe -print -quit 2>/dev/null; }

cfg=$(configurator)
if [ -z \"$cfg\" ]; then
  python3 \"$proton\" run \"$setup\" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-
  cfg=$(configurator)
fi
echo \"configurator: $cfg\"
ls -l /dev/hidraw*
python3 \"$proton\" run \"$cfg\"
\"${proton%/proton}/files/bin/wineserver\" -w
"
                             #$ge-proton #$redragon-setup)))
                 (chmod (string-append bin "/redragon-mouse") #o755)
                 (call-with-output-file (string-append apps "/redragon-mouse.desktop")
                   (lambda (port)
                     (display "[Desktop Entry]
Type=Application
Name=Redragon Mouse
Exec=redragon-mouse
Terminal=false
Categories=Settings;HardwareSettings;
" port)))))))
         (home-page "https://redragonshop.com/blogs/product-download/redragon-m901k-gaming-mice")
         (synopsis "Redragon M901-K mouse configurator under GE-Proton")
         (description "Runs Redragon's Windows configurator for the M901-K in a Wine
prefix under GE-Proton.")
         (license ((@ (nonguix licenses) nonfree) "https://redragonshop.com")))))

(define-public redragon-mouse
  (and (nonguix-available?)
       (proton-container "redragon-mouse" redragon-run
         "Redragon's mouse configurator in a Guix FHS container under
GE-Proton, with its prefix in
@file{$HOME/.local/share/guix-sandbox-home/Games/redragon}.")))
