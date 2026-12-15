(define-module (dots packages wow-addons)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module ((nonguix licenses) #:prefix nonfree:)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system copy)
  #:use-module (gnu packages compression)
  #:export (wow-addon wow-addon-folders))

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
  (wow-addon "wow-rxp-guides" "4.11.43"
             "https://github.com/RestedXP/RXPGuides/releases/download/v4.11.43/RXPGuides-v4.11.43.zip"
             "RXPGuides-v4.11.43.zip"
             "1lggsb826dh8vsxbirwlyfq7kxdqzwsvmrkgk22l4ddqzn1agjfy"
             '("RXPGuides")
             #:home-page "https://github.com/RestedXP/RXPGuides"
             #:synopsis "RestedXP leveling guides"
             #:license (nonfree:nonfree "https://github.com/RestedXP/RXPGuides/blob/master/LICENSE")))
