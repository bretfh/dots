(define-module (dots packages devel rea)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix base64)
  #:use-module (guix build-system copy)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages java)
  #:use-module (dots packages devel ghidra)
  #:use-module (dots packages lang node))

(define %rea-lock
  '(("node_modules/@babel/helper-string-parser"
    "https://registry.npmjs.org/@babel/helper-string-parser/-/helper-string-parser-8.0.6.tgz"
    "sha512-+6HYEBnsDRZHJtUTAEfMQd0zMDqdFHS7C+5vAsEZqBUr3vEMWOWlHJ0Jz1gS8jJIlCvLsuA6ivmeoqzH936YcA==")
   ("node_modules/@babel/helper-validator-identifier"
    "https://registry.npmjs.org/@babel/helper-validator-identifier/-/helper-validator-identifier-8.0.6.tgz"
    "sha512-HYx0YmuchRxRSpnjvcNffnPS8DCauKNmnumIuHG3jnQAVewRA7kfJGwF13ayEpSZs7s4R/oBH4eppuXcAQd5JQ==")
   ("node_modules/@babel/parser"
    "https://registry.npmjs.org/@babel/parser/-/parser-8.0.4.tgz"
    "sha512-srpptsAkEbbNIC/q8nT7o+m6CQe8CJUTV/t7MYc9NnWlgYVtHOb7JH6SorxMhN0kuRJjVqXbKClG6xSbPtzz+g==")
   ("node_modules/@babel/types"
    "https://registry.npmjs.org/@babel/types/-/types-8.0.4.tgz"
    "sha512-eY+Yn3dCqTGmyiq2QRU66lA5FL8lqqqvecHt0fF3uHONIa7ToYsaCiWV8lOKqAs0Rb2SjixiKFROngnulPtt2g==")
   ("node_modules/@cfworker/json-schema"
    "https://registry.npmjs.org/@cfworker/json-schema/-/json-schema-4.1.1.tgz"
    "sha512-gAmrUZSGtKc3AiBL71iNWxDsyUC5uMaKKGdvzYsBoTW/xi42JQHl7eKV2OYzCUqvc+D2RCcf7EXY2iCyFIk6og==")
   ("node_modules/@clack/core"
    "https://registry.npmjs.org/@clack/core/-/core-1.4.3.tgz"
    "sha512-/kr3UWNtdJfxZtPgDqUOmG2pvwlmcLGheex5yiZKdwbzZJxhV+HMNR9QNmyY5cGwTNV6LrR7Jtp+KjhUAP1qBQ==")
   ("node_modules/@clack/prompts"
    "https://registry.npmjs.org/@clack/prompts/-/prompts-1.7.0.tgz"
    "sha512-y7/yvZ2TPAnR9+jnc00klvNNLkJiXFFrQA/hlLCcxA9a2A4zQIOimyFQ9XfwYKiGD1fb5GY8vbKIIgO8d5Tb2A==")
   ("node_modules/@electron/asar"
    "https://registry.npmjs.org/@electron/asar/-/asar-4.2.0.tgz"
    "sha512-npW1NW5yy8EB9XY/vEw9sUdgmq0sJEhmSBb6bqyFOAw1CSkrhvAvO6QWlW8CdIMo8VN1lkdF345l/MeW0LrY0Q==")
   ("node_modules/@jridgewell/resolve-uri"
    "https://registry.npmjs.org/@jridgewell/resolve-uri/-/resolve-uri-3.1.2.tgz"
    "sha512-bRISgCIjP20/tbWSPWMEi54QVPRZExkuD9lJL+UIxUKtwVJA8wW1Trb1jMs1RFXo1CBTNZ/5hpC9QvmKWdopKw==")
   ("node_modules/@jridgewell/sourcemap-codec"
    "https://registry.npmjs.org/@jridgewell/sourcemap-codec/-/sourcemap-codec-1.6.0.tgz"
    "sha512-T7jf+5zgsZHwNJ4lvQ7/aezbyk0nNX+zJVWpmHA7VYsEx7a7qr5Rg5IbtJFqkgze5Y2sruq1RUY8Q837Od7iFw==")
   ("node_modules/@jridgewell/trace-mapping"
    "https://registry.npmjs.org/@jridgewell/trace-mapping/-/trace-mapping-0.3.31.tgz"
    "sha512-zzNR+SdQSDJzc8joaeP8QQoCQr8NuYx2dIIytl1QeBEZHJ9uW6hebsrYgbz8hJwUQao3TWCMtmfV8Nu1twOLAw==")
   ("node_modules/@lydell/node-pty"
    "https://registry.npmjs.org/@lydell/node-pty/-/node-pty-1.1.0.tgz"
    "sha512-VDD8LtlMTOrPKWMXUAcB9+LTktzuunqrMwkYR1DMRBkS6LQrCt+0/Ws1o2rMml/n3guePpS7cxhHF7Nm5K4iMw==")
   ("node_modules/@lydell/node-pty-linux-x64"
    "https://registry.npmjs.org/@lydell/node-pty-linux-x64/-/node-pty-linux-x64-1.1.0.tgz"
    "sha512-NcNqRTD14QT+vXcEuqSSvmWY+0+WUBn2uRE8EN0zKtDpIEr9d+YiFj16Uqds6QfcLCHfZmC+Ls7YzwTaqDnanA==")
   ("node_modules/@modelcontextprotocol/client"
    "https://registry.npmjs.org/@modelcontextprotocol/client/-/client-2.3.1.tgz"
    "sha512-mIGZXpHsjnZ6lD+gD/WCMpR5k8yVQQ8nNFH1N0Srf7AvnwTUMYD6pvTY8ng2+He5FfV7YMZLmrjL7cLa/cc3dQ==")
   ("node_modules/@modelcontextprotocol/core"
    "https://registry.npmjs.org/@modelcontextprotocol/core/-/core-2.3.1.tgz"
    "sha512-laVmIhPGpWi7rG9q+0UigblRN0Hws/Yjlb6qLFtVqryXVLkc4h+yN8z731POD2LnAGQlFe7/tXhUm7Bi0YB91g==")
   ("node_modules/@modelcontextprotocol/server"
    "https://registry.npmjs.org/@modelcontextprotocol/server/-/server-2.3.1.tgz"
    "sha512-e59MfWuSssj6DoQ96JCTqdW1AXT5/XtnTl0WWd6MU1Ka434fFUGGosCLJbGNySDhHGvxQWoRWK137FXYFkYNWw==")
   ("node_modules/@pinojs/redact"
    "https://registry.npmjs.org/@pinojs/redact/-/redact-0.4.0.tgz"
    "sha512-k2ENnmBugE/rzQfEcdWHcCY+/FM3VLzH9cYEsbdsoqrvzAKRhUZeRNhAZvB8OitQJ1TBed3yqWtdjzS6wJKBwg==")
   ("node_modules/@scalar/openapi-types"
    "https://registry.npmjs.org/@scalar/openapi-types/-/openapi-types-0.8.0.tgz"
    "sha512-WmaxVSfvY5K/TwcG2B2TU1WOe1As1uc2s7myswtP6dBlcjU3hM08SApxv/jmyGaCE8t4gO5BBhmHY4pDUfmr2g==")
   ("node_modules/@toon-format/toon"
    "https://registry.npmjs.org/@toon-format/toon/-/toon-2.3.1.tgz"
    "sha512-sWqEMeAJGMda9qRrfPKrX3C4c33CO9SJuvJzzrcBEn5sbDB+k6pSLkDsfN0rVnLQwR97MV3sDgVbcxQNsq8xVw==")
   ("node_modules/@xmldom/xmldom"
    "https://registry.npmjs.org/@xmldom/xmldom/-/xmldom-0.9.12.tgz"
    "sha512-5AXjrcMClTryPe9LgZrygpB1lj7s0S9E0+W+AHaVKAVyHanafK86iPSvG5xHVSp/jC+VH1UXu0TAEmY279xH7A==")
   ("node_modules/@xterm/addon-serialize"
    "https://registry.npmjs.org/@xterm/addon-serialize/-/addon-serialize-0.14.0.tgz"
    "sha512-uteyTU1EkrQa2Ux6P/uFl2fzmXI46jy5uoQMKEOM0fKTyiW7cSn0WrFenHm5vO5uEXX/GpwW/FgILvv3r0WbkA==")
   ("node_modules/@xterm/headless"
    "https://registry.npmjs.org/@xterm/headless/-/headless-6.0.0.tgz"
    "sha512-5Yj1QINYCyzrZtf8OFIHi47iQtI+0qYFPHmouEfG8dHNxbZ9Tb9YGSuLcsEwj9Z+OL75GJqPyJbyoFer80a2Hw==")
   ("node_modules/@zip.js/zip.js"
    "https://registry.npmjs.org/@zip.js/zip.js/-/zip.js-2.15.0.tgz"
    "sha512-hYAuHAaWjt0axbofaDL5XUlmrQPsBDcK3f45ApZuh6N+8UGVk26GoGdtGDvcvzahsHytTQ6DtBVXwG9IcCMjjQ==")
   ("node_modules/abort-controller"
    "https://registry.npmjs.org/abort-controller/-/abort-controller-3.0.0.tgz"
    "sha512-h8lQ8tacZYnR3vNQTgibj+tODHI5/+l06Au2Pcriv/Gmet0eaj4TwWH41sO9wnHDiQsEj19q0drzdWdeAHtweg==")
   ("node_modules/ajv"
    "https://registry.npmjs.org/ajv/-/ajv-8.20.0.tgz"
    "sha512-Thbli+OlOj+iMPYFBVBfJ3OmCAnaSyNn4M1vz9T6Gka5Jt9ba/HIR56joy65tY6kx/FCF5VXNB819Y7/GUrBGA==")
   ("node_modules/ajv-formats"
    "https://registry.npmjs.org/ajv-formats/-/ajv-formats-3.0.1.tgz"
    "sha512-8iUql50EUR+uUcdRQ3HDqa6EVyo3docL8g5WJ3FNcWmu62IbkGUue/pEyLBW8VGKKucTPgqeks4fIU1DA4yowQ==")
   ("node_modules/async-lock"
    "https://registry.npmjs.org/async-lock/-/async-lock-1.4.1.tgz"
    "sha512-Az2ZTpuytrtqENulXwO3GGv1Bztugx6TT37NIo7imr/Qo0gsYiGtSdBa2B6fsXhTpVZDNfu1Qn3pk531e3q+nQ==")
   ("node_modules/atomic-sleep"
    "https://registry.npmjs.org/atomic-sleep/-/atomic-sleep-1.0.0.tgz"
    "sha512-kNOjDqAh7px0XWNI+4QbzoiR/nTkHAWNud2uvnJquD1/x5a7EQZMJT0AczqK0Qn67oY/TTQ1LbUKajZpp3I9tQ==")
   ("node_modules/available-typed-arrays"
    "https://registry.npmjs.org/available-typed-arrays/-/available-typed-arrays-1.0.7.tgz"
    "sha512-wvUjBtSGN7+7SjNpq/9M2Tg350UZD3q62IFZLbRAR1bSMlCo1ZaeW+BJ+D090e4hIIZLBcTDWe4Mh4jvUDajzQ==")
   ("node_modules/balanced-match"
    "https://registry.npmjs.org/balanced-match/-/balanced-match-4.0.4.tgz"
    "sha512-BLrgEcRTwX2o6gGxGOCNyMvGSp35YofuYzw9h1IMTRmKqttAZZVU67bdb9Pr2vUHA8+j3i2tJfjO6C6+4myGTA==")
   ("node_modules/base64-js"
    "https://registry.npmjs.org/base64-js/-/base64-js-1.5.1.tgz"
    "sha512-AKpaYlHn8t4SVbOHCy+b5+KKgvR4vrsD8vbvrbiQJps7fKDTkjkDry6ji0rUJjC0kzbNePLwzxq8iypo41qeWA==")
   ("node_modules/brace-expansion"
    "https://registry.npmjs.org/brace-expansion/-/brace-expansion-5.0.12.tgz"
    "sha512-YovQ3rzhaLMIrDjNDMkNS01tea93qhEhG5xy8f6+R0l+dw3Ki+5sCoIoI942iuLZTHWogWktgwVDhU09iNEimQ==")
   ("node_modules/buffer"
    "https://registry.npmjs.org/buffer/-/buffer-6.0.3.tgz"
    "sha512-FTiCpNxtwiZZHEZbcbTIcZjERVICn9yq/pDFkTl95/AxzD1naBctN7YO68riM/gLSDY7sdrMby8hofADYuuqOA==")
   ("node_modules/call-bind"
    "https://registry.npmjs.org/call-bind/-/call-bind-1.0.9.tgz"
    "sha512-a/hy+pNsFUTR+Iz8TCJvXudKVLAnz/DyeSUo10I5yvFDQJBFU2s9uqQpoSrJlroHUKoKqzg+epxyP9lqFdzfBQ==")
   ("node_modules/call-bind-apply-helpers"
    "https://registry.npmjs.org/call-bind-apply-helpers/-/call-bind-apply-helpers-1.0.2.tgz"
    "sha512-Sp1ablJ0ivDkSzjcaJdxEunN5/XvksFJ2sMBFfq6x0ryhQV/2b/KwFe21cMpmHtPOSij8K99/wSfoEuTObmuMQ==")
   ("node_modules/call-bound"
    "https://registry.npmjs.org/call-bound/-/call-bound-1.0.4.tgz"
    "sha512-+ys997U96po4Kx/ABpBCqhA9EuxJaQWDQg7295H4hBphv3IZg0boBKuwYpt4YXp6MZ5AmZQnU/tyMTlRpaSejg==")
   ("node_modules/canonicalize"
    "https://registry.npmjs.org/canonicalize/-/canonicalize-3.0.0.tgz"
    "sha512-yYLfHyDMIXRyRqsKBRLX023riFLpXY2YOfdtqKXZRZy9qsfOJ9U+4F9YZL7MEzL5+ziN2x2nlBvY/Voi3EBljA==")
   ("node_modules/clean-git-ref"
    "https://registry.npmjs.org/clean-git-ref/-/clean-git-ref-2.0.1.tgz"
    "sha512-bLSptAy2P0s6hU4PzuIMKmMJJSE6gLXGH1cntDu7bWJUksvuM+7ReOK61mozULErYvP6a15rnYl0zFDef+pyPw==")
   ("node_modules/commander"
    "https://registry.npmjs.org/commander/-/commander-13.1.0.tgz"
    "sha512-/rFeCpNJQbhSZjGVwO9RFV3xPqbnERS8MmIQzCtD/zl6gpJuV/bMLuN92oG3F7d8oDEHHRrujSXNUr8fpjntKw==")
   ("node_modules/crc-32"
    "https://registry.npmjs.org/crc-32/-/crc-32-1.2.2.tgz"
    "sha512-ROmzCKrTnOwybPcJApAA6WBWij23HVfGVNKqqrZpuyZOHqK2CwHSvpGuyt/UNNvaIjEd8X5IFGp4Mh+Ie1IHJQ==")
   ("node_modules/cross-spawn"
    "https://registry.npmjs.org/cross-spawn/-/cross-spawn-7.0.6.tgz"
    "sha512-uV2QOWP2nWzsy2aMp8aRibhi9dlzF5Hgh5SHaB9OiTGEyDTiJJyx0uy51QXdyWbtAHNua4XJzUKca3OzKUd3vA==")
   ("node_modules/decompress-response"
    "https://registry.npmjs.org/decompress-response/-/decompress-response-6.0.0.tgz"
    "sha512-aW35yZM6Bb/4oJlZncMH2LCoZtJXTRxES17vE3hoRiowU2kWHaJKFkSBDnDR+cm9J+9QhXmREyIfv0pji9ejCQ==")
   ("node_modules/define-data-property"
    "https://registry.npmjs.org/define-data-property/-/define-data-property-1.1.4.tgz"
    "sha512-rBMvIzlpA8v6E+SJZoo++HAYqsLrkg7MSfIinMPFhmkorw7X+dOXVJQs+QT69zGkzMyfDnIMN2Wid1+NbL3T+A==")
   ("node_modules/diff"
    "https://registry.npmjs.org/diff/-/diff-9.0.0.tgz"
    "sha512-svtcdpS8CgJyqAjEQIXdb3OjhFVVYjzGAPO8WGCmRbrml64SPw/jJD4GoE98aR7r25A0XcgrK3F02yw9R/vhQw==")
   ("node_modules/diff3"
    "https://registry.npmjs.org/diff3/-/diff3-0.0.3.tgz"
    "sha512-iSq8ngPOt0K53A6eVr4d5Kn6GNrM2nQZtC740pzIriHtn4pOQ2lyzEXQMBeVcWERN0ye7fhBsk9PbLLQOnUx/g==")
   ("node_modules/dunder-proto"
    "https://registry.npmjs.org/dunder-proto/-/dunder-proto-1.0.1.tgz"
    "sha512-KIN/nDJBQRcXw0MLVhZE9iQHmG68qAVIBg9CqmUYjmQIhgij9U5MFvrqkUL5FbtyyzZuOeOt0zdeRe4UY7ct+A==")
   ("node_modules/entities"
    "https://registry.npmjs.org/entities/-/entities-8.1.0.tgz"
    "sha512-kxL7msIffSuh9aaFAMD7rxAIuTRMAHMeBtgHW2yUdWw732ZNh4MehkF2gdjvtdmikkaIP9bFDDJOPlsvm7avrA==")
   ("node_modules/es-define-property"
    "https://registry.npmjs.org/es-define-property/-/es-define-property-1.0.1.tgz"
    "sha512-e3nRfgfUZ4rNGL232gUgX06QNyyez04KdjFrF+LTRoOXmrOgFKDg4BCdsjW8EnT69eqdYGmRpJwiPVYNrCaW3g==")
   ("node_modules/es-errors"
    "https://registry.npmjs.org/es-errors/-/es-errors-1.3.0.tgz"
    "sha512-Zf5H2Kxt2xjTvbJvP2ZWLEICxA6j+hAmMzIlypy4xcBg1vKVnx89Wy0GbS+kf5cwCVFFzdCFh2XSCFNULS6csw==")
   ("node_modules/es-object-atoms"
    "https://registry.npmjs.org/es-object-atoms/-/es-object-atoms-1.1.2.tgz"
    "sha512-HWcBoN6NileqtSydK2FqHbS/LoDd2pqrnQHLyJzBj4kOp/ky2MWMN694xOfkK8/SnUsW2DH7EfyVlydKCsm1Zw==")
   ("node_modules/event-target-shim"
    "https://registry.npmjs.org/event-target-shim/-/event-target-shim-5.0.1.tgz"
    "sha512-i/2XbnSz/uxRCU6+NdVJgKWDTM427+MqYbkQzD321DuCQJUqOuJKIA0IM2+W2xtYHdKOmZ4dR6fExsd4SXL+WQ==")
   ("node_modules/events"
    "https://registry.npmjs.org/events/-/events-3.3.0.tgz"
    "sha512-mQw+2fkQbALzQ7V0MY0IqdnXNOeTtP4r0lN9z7AAawCXgqea7bDii20AYrIBrFd/Hx0M2Ocz6S111CaFkUcb0Q==")
   ("node_modules/eventsource"
    "https://registry.npmjs.org/eventsource/-/eventsource-3.0.7.tgz"
    "sha512-CRT1WTyuQoD771GW56XEZFQ/ZoSfWid1alKGDYMmkt2yl8UXrVR4pspqWNEcqKvVIzg6PAltWjxcSSPrboA4iA==")
   ("node_modules/eventsource-parser"
    "https://registry.npmjs.org/eventsource-parser/-/eventsource-parser-3.1.1.tgz"
    "sha512-EKN1vKAMcZ8MlYMpaNuxN6R9yakzH6uajHcHVTqWJzvu5pWw9DyhbP35HH8MVBQ+dZjAfDxk+A8NiR9KWaXiyQ==")
   ("node_modules/evmole"
    "https://registry.npmjs.org/evmole/-/evmole-0.9.3.tgz"
    "sha512-UhO5HMAoEPCupSxvBJPlm/L0Qk/KVJ/OJo3r4EyhXADIEHqU5aTkAzsBfzk4lXGjqxVnaYbh1GPSmZtmSHFnQQ==")
   ("node_modules/fast-deep-equal"
    "https://registry.npmjs.org/fast-deep-equal/-/fast-deep-equal-3.1.3.tgz"
    "sha512-f3qQ9oQy9j2AhBe/H9VC91wLmKBCCU/gDOnKNAYG5hswO7BLKj09Hc5HYNz9cGI++xlpDCIgDaitVs03ATR84Q==")
   ("node_modules/fast-string-truncated-width"
    "https://registry.npmjs.org/fast-string-truncated-width/-/fast-string-truncated-width-3.0.3.tgz"
    "sha512-0jjjIEL6+0jag3l2XWWizO64/aZVtpiGE3t0Zgqxv0DPuxiMjvB3M24fCyhZUO4KomJQPj3LTSUnDP3GpdwC0g==")
   ("node_modules/fast-string-width"
    "https://registry.npmjs.org/fast-string-width/-/fast-string-width-3.0.2.tgz"
    "sha512-gX8LrtNEI5hq8DVUfRQMbr5lpaS4nMIWV+7XEbXk2b8kiQIizgnlr12B4dA3ZEx3308ze0O4Q1R+cHts8kyUJg==")
   ("node_modules/fast-uri"
    "https://registry.npmjs.org/fast-uri/-/fast-uri-3.1.8.tgz"
    "sha512-GZMtZUTNRpOVIECoXwLNZS5xUGE+mVNbTB8h/7Rwh2TFWcBQiPzTgyZi05BF9UMZKkLJv8XBRJTlU7zg8+ZfMg==")
   ("node_modules/fast-wrap-ansi"
    "https://registry.npmjs.org/fast-wrap-ansi/-/fast-wrap-ansi-0.2.2.tgz"
    "sha512-7F2Fl+TjRSenLqlU3UjSH0iyqopqoZIu7eZVpEirP2g1GtWa2G/ecEmBdgz31+Mxr+ELclgg6sokpSFIQiZ02Q==")
   ("node_modules/for-each"
    "https://registry.npmjs.org/for-each/-/for-each-0.3.5.tgz"
    "sha512-dKx12eRCVIzqCxFGplyFKJMPvLEWgmNtUrpTiJIR5u97zEhRG8ySrtboPHZXx7daLxQVrl643cTzbab2tkQjxg==")
   ("node_modules/function-bind"
    "https://registry.npmjs.org/function-bind/-/function-bind-1.1.2.tgz"
    "sha512-7XHNxH7qX9xG5mIwxkhumTox/MIRNcOgDrxWsMt2pAr23WHp6MrRlN7FBSFpCpr+oVO0F744iUgR82nJMfG2SA==")
   ("node_modules/get-intrinsic"
    "https://registry.npmjs.org/get-intrinsic/-/get-intrinsic-1.3.0.tgz"
    "sha512-9fSjSaos/fRIVIp+xSJlE6lfwhES7LNtKaCBIamHsjr2na1BiABJPo0mOjjz8GJDURarmCPGqaiVg5mfjb98CQ==")
   ("node_modules/get-proto"
    "https://registry.npmjs.org/get-proto/-/get-proto-1.0.1.tgz"
    "sha512-sTSfBjoXBp89JvIKIefqw7U2CCebsc74kiY6awiGogKtoSGbgjYE/G/+l9sF3MWFPNc9IcoOC4ODfKHfxFmp0g==")
   ("node_modules/glob"
    "https://registry.npmjs.org/glob/-/glob-13.0.6.tgz"
    "sha512-Wjlyrolmm8uDpm/ogGyXZXb1Z+Ca2B8NbJwqBVg0axK9GbBeoS7yGV6vjXnYdGm6X53iehEuxxbyiKp8QmN4Vw==")
   ("node_modules/gopd"
    "https://registry.npmjs.org/gopd/-/gopd-1.2.0.tgz"
    "sha512-ZUKRh6/kUFoAiTAtTYPZJ3hw9wNxx+BIBOijnlG9PnrJsCcSjs1wyyD6vJpaYtgnzDrKYRSqf3OO6Rfa93xsRg==")
   ("node_modules/har-schema"
    "https://registry.npmjs.org/har-schema/-/har-schema-2.0.0.tgz"
    "sha512-Oqluz6zhGX8cyRaTQlFMPw80bSJVG2x/cFb8ZPhUILGgHka9SsokCCOQgpveePerqidZOrT14ipqfJb7ILcW5Q==")
   ("node_modules/has-property-descriptors"
    "https://registry.npmjs.org/has-property-descriptors/-/has-property-descriptors-1.0.2.tgz"
    "sha512-55JNKuIW+vq4Ke1BjOTjM2YctQIvCT7GFzHwmfZPGo5wnrgkid0YQtnAleFSqumZm4az3n2BS+erby5ipJdgrg==")
   ("node_modules/has-symbols"
    "https://registry.npmjs.org/has-symbols/-/has-symbols-1.1.0.tgz"
    "sha512-1cDNdwJ2Jaohmb3sg4OmKaMBwuC48sYni5HUw2DvsC8LjGTLK9h+eb1X6RyuOHe4hT0ULCW68iomhjUoKUqlPQ==")
   ("node_modules/has-tostringtag"
    "https://registry.npmjs.org/has-tostringtag/-/has-tostringtag-1.0.2.tgz"
    "sha512-NqADB8VjPFLM2V0VvHUewwwsw0ZWBaIdgo+ieHtK3hasLz4qeCRjYcqfB6AQrBggRKppKF8L52/VqdVsO47Dlw==")
   ("node_modules/hasown"
    "https://registry.npmjs.org/hasown/-/hasown-2.0.4.tgz"
    "sha512-T2UbfbBEF32wiepXIsMlTW9+dDYC6wMh/t/vYA4tuOMKqWz/n3vr1NFSxQiyP+zk2mXsoMA/i/7qV6LKut1t1A==")
   ("node_modules/ieee754"
    "https://registry.npmjs.org/ieee754/-/ieee754-1.2.1.tgz"
    "sha512-dcyqhDvX1C46lXZcVqCpK+FtMRQVdIMN6/Df5js2zouUsqG7I6sFxitIC+7KYK29KdXOLHdu9zL4sFnoVQnqaA==")
   ("node_modules/ignore"
    "https://registry.npmjs.org/ignore/-/ignore-7.0.6.tgz"
    "sha512-BAg6QkE8W+TuQLrrw0Ugr7HegXduRuuj8/ti2kSOc+jz1dmx8/WNcjr6XGnq5YpDWxFwwaavqD0+jIUOKelTsw==")
   ("node_modules/imurmurhash"
    "https://registry.npmjs.org/imurmurhash/-/imurmurhash-0.1.4.tgz"
    "sha512-JmXMZ6wuvDmLiHEml9ykzqO6lwFbof0GG4IkcGaENdCRDDmMVnny7s5HsIgHCbaq0w2MyPhDqkhTUgS2LU2PHA==")
   ("node_modules/incur"
    "https://registry.npmjs.org/incur/-/incur-0.6.1.tgz"
    "sha512-QgaPKsKH+/3SLdUTSkCYwMWzL56vO3wn7iheEwKE0jOtWSa9Irzn8KeyhkRIkTzHW0ReiQwo0EtT8bBGR9PpMw==")
   ("node_modules/incur/node_modules/@modelcontextprotocol/server"
    "https://registry.npmjs.org/@modelcontextprotocol/server/-/server-2.0.0-alpha.4.tgz"
    "sha512-/KEo3ZJ50HlagHp0lz2vPgfBZFtXHu6zTBXT9XqPc+4O9i4+IbBVWKq/a9yAfv/ifp0u3+mRo8SUk5kMKzhN8A==")
   ("node_modules/inherits"
    "https://registry.npmjs.org/inherits/-/inherits-2.0.4.tgz"
    "sha512-k/vGaX4/Yla3WzyMCvTQOXYeIHvqOKtnqBduzTHpzpQZzAskKMhZ2K+EnBiSM9zGSoIFeMpXKxa4dYeZIQqewQ==")
   ("node_modules/is-callable"
    "https://registry.npmjs.org/is-callable/-/is-callable-1.2.7.tgz"
    "sha512-1BC0BVFhS/p0qtw6enp8e+8OD0UrK0oFLztSjNzhcKA3WDuJxxAPXzPuPtKkjEY9UUoEWlX/8fgKeu2S8i9JTA==")
   ("node_modules/is-typed-array"
    "https://registry.npmjs.org/is-typed-array/-/is-typed-array-1.1.15.tgz"
    "sha512-p3EcsicXjit7SaskXHs1hA91QxgTw46Fv6EFKKGS5DRFLD8yKnohjF3hxoju94b/OcMZoQukzpPpBE9uLVKzgQ==")
   ("node_modules/isarray"
    "https://registry.npmjs.org/isarray/-/isarray-2.0.5.tgz"
    "sha512-xHjhDr3cNBK0BzdUJSPXZntQUx/mwMS5Rw4A7lPJ90XGAO6ISP/ePDNuo0vhqOZU+UD5JoodwCAAoZQd3FeAKw==")
   ("node_modules/isexe"
    "https://registry.npmjs.org/isexe/-/isexe-2.0.0.tgz"
    "sha512-RHxMLp9lnKHGHRng9QFhRCMbYAcVpn69smSGcq3f36xjgVVWThj4qqLbTLlq7Ssj8B+fIQ1EuCEGI2lKsyQeIw==")
   ("node_modules/isomorphic-git"
    "https://registry.npmjs.org/isomorphic-git/-/isomorphic-git-1.38.7.tgz"
    "sha512-2J2rCV7gTgcpscEDT7PjU5shbsKKI10E4RqBlPDI3LmMXDjSKsN2w1jTIKiay14v87sPDfXjJkgp/Rrxc0zlSg==")
   ("node_modules/isomorphic-git/node_modules/ignore"
    "https://registry.npmjs.org/ignore/-/ignore-5.3.2.tgz"
    "sha512-hsBTNUqQTDwkWtcdYI2i06Y/nUBEsNEDJKjWdigLvegy8kDuJAS8uRlpkkcQpyEXL0Z/pjDy5HBmMjRCJ2gq+g==")
   ("node_modules/jose"
    "https://registry.npmjs.org/jose/-/jose-6.2.12.tgz"
    "sha512-9NiFmJEex0sy2Dk58j2UGBSHgUs2ypF9eZSu4L6vjOX3Dp96Sw1F3uL+H+D1sx02jZZdzUT0HgvCy59CuvXcWw==")
   ("node_modules/json-schema-traverse"
    "https://registry.npmjs.org/json-schema-traverse/-/json-schema-traverse-1.0.0.tgz"
    "sha512-NM8/P9n3XjXhIZn1lLhkFaACTOURQXjWhV4BA/RnOv8xvgqtqpAX9IO4mRQxSx1Rlo4tqzeqb0sOlruaOy3dug==")
   ("node_modules/jsonc-parser"
    "https://registry.npmjs.org/jsonc-parser/-/jsonc-parser-3.3.1.tgz"
    "sha512-HUgH65KyejrUFPvHFPbqOY0rsFip3Bo5wb4ngvdi1EpCYWUQDC5V+Y7mZws+DLkr4M//zQJoanu1SP+87Dv1oQ==")
   ("node_modules/lossless-json"
    "https://registry.npmjs.org/lossless-json/-/lossless-json-4.3.1.tgz"
    "sha512-SqD/Bg3ZfltBJ2Z14hJ/BihnvtV553WO4g9/ePtlp4lrnl9jF3AdIJt53A/Wkg/0Li+LMfxaBqgx1MiFZdQlpQ==")
   ("node_modules/lru-cache"
    "https://registry.npmjs.org/lru-cache/-/lru-cache-11.5.3.tgz"
    "sha512-U4N8FgzmWxc8k1VH8Kr6lQg18U7Fjvby6wXHVRX/ZZ7IwWbRMgrRbP0Wrb5q5NVinryp4SQampHKdvtecItxUg==")
   ("node_modules/math-intrinsics"
    "https://registry.npmjs.org/math-intrinsics/-/math-intrinsics-1.1.0.tgz"
    "sha512-/IXtbwEk5HTPyEwyKX6hGkYXxM9nbj64B+ilVJnC/R6B0pH5G4V3b0pVbL7DBj4tkhBAppbQUlf6F6Xl9LHu1g==")
   ("node_modules/mimic-response"
    "https://registry.npmjs.org/mimic-response/-/mimic-response-3.1.0.tgz"
    "sha512-z0yWI+4FDrrweS8Zmt4Ej5HdJmky15+L2e6Wgn3+iK5fWzb6T3fhNFq2+MeTRb064c6Wr4N/wv0DzQTjNzHNGQ==")
   ("node_modules/minimatch"
    "https://registry.npmjs.org/minimatch/-/minimatch-10.2.6.tgz"
    "sha512-vpLQEs+VLCr1nU0BXS07maYoFwlDAH0gngQuuttxIwutDFEMHq2blX+8vpgxDdK3J1PwjCJiep77OitTZ4Ll1A==")
   ("node_modules/minimist"
    "https://registry.npmjs.org/minimist/-/minimist-1.2.8.tgz"
    "sha512-2yyAR8qBkN3YuheJanUpWC5U3bb5osDywNB8RzDVlDwDHbocAJveqqj1u8+SVD7jkWT4yvsHCpWqqWqAxb0zCA==")
   ("node_modules/minimisted"
    "https://registry.npmjs.org/minimisted/-/minimisted-2.0.1.tgz"
    "sha512-1oPjfuLQa2caorJUM8HV8lGgWCc0qqAO1MNv/k05G4qslmsndV/5WdNZrqCiyqiz3wohia2Ij2B7w2Dr7/IyrA==")
   ("node_modules/minipass"
    "https://registry.npmjs.org/minipass/-/minipass-7.1.3.tgz"
    "sha512-tEBHqDnIoM/1rXME1zgka9g6Q2lcoCkxHLuc7ODJ5BxbP5d4c2Z5cGgtXAku59200Cx7diuHTOYfSBD8n6mm8A==")
   ("node_modules/on-exit-leak-free"
    "https://registry.npmjs.org/on-exit-leak-free/-/on-exit-leak-free-2.1.2.tgz"
    "sha512-0eJJY6hXLGf1udHwfNftBqH+g73EU4B504nZeKpz1sYRKafAghwxEJunB2O7rDZkL4PGfsMVnTXZ2EjibbqcsA==")
   ("node_modules/once"
    "https://registry.npmjs.org/once/-/once-1.4.0.tgz"
    "sha512-lNaJgI+2Q5URQBkccEKHTQOPaXdUxnZZElQTZY0MFUAuaEqe1E+Nyvgdz/aIyNi6Z9MzO5dv1H8n58/GELp3+w==")
   ("node_modules/pako"
    "https://registry.npmjs.org/pako/-/pako-1.0.11.tgz"
    "sha512-4hLB8Py4zZce5s4yd9XzopqwVv/yGNhV1Bl8NTmCq1763HeK2+EwVTv+leGeL13Dnh2wfbqowVPXCIO0z4taYw==")
   ("node_modules/parse5"
    "https://registry.npmjs.org/parse5/-/parse5-8.0.1.tgz"
    "sha512-z1e/HMG90obSGeidlli3hj7cbocou0/wa5HacvI3ASx34PecNjNQeaHNo5WIZpWofN9kgkqV1q5YvXe3F0FoPw==")
   ("node_modules/path-key"
    "https://registry.npmjs.org/path-key/-/path-key-3.1.1.tgz"
    "sha512-ojmeN0qd+y0jszEtoY48r0Peq5dwMEkIlCOu6Q5f41lfkswXuKtYrhgoTpLnyIcHm24Uhqx+5Tqm2InSwLhE6Q==")
   ("node_modules/path-scurry"
    "https://registry.npmjs.org/path-scurry/-/path-scurry-2.0.2.tgz"
    "sha512-3O/iVVsJAPsOnpwWIeD+d6z/7PmqApyQePUtCndjatj/9I5LylHvt5qluFaBT3I5h3r1ejfR056c+FCv+NnNXg==")
   ("node_modules/pify"
    "https://registry.npmjs.org/pify/-/pify-4.0.1.tgz"
    "sha512-uB80kBFb/tfd68bVleG9T5GGsGPjJrLAUpR5PZIrhBnIaRTQRjqdJSsIKkOP6OAIFbj7GOrcudc5pNjZ+geV2g==")
   ("node_modules/pino"
    "https://registry.npmjs.org/pino/-/pino-10.4.0.tgz"
    "sha512-bk1ZMTwG/Vymx+zPoa28MhNzucFvXJWp3csrSuxuHPSMeUettaCoQ5Jvg07mtC4JGNpcfTwz41oVCnNgBK9+vA==")
   ("node_modules/pino-abstract-transport"
    "https://registry.npmjs.org/pino-abstract-transport/-/pino-abstract-transport-3.0.0.tgz"
    "sha512-wlfUczU+n7Hy/Ha5j9a/gZNy7We5+cXp8YL+X+PG8S0KXxw7n/JXA3c46Y0zQznIJ83URJiwy7Lh56WLokNuxg==")
   ("node_modules/pino-std-serializers"
    "https://registry.npmjs.org/pino-std-serializers/-/pino-std-serializers-7.1.0.tgz"
    "sha512-BndPH67/JxGExRgiX1dX0w1FvZck5Wa4aal9198SrRhZjH3GxKQUKIBnYJTdj2HDN3UQAS06HlfcSbQj2OHmaw==")
   ("node_modules/pkce-challenge"
    "https://registry.npmjs.org/pkce-challenge/-/pkce-challenge-5.0.1.tgz"
    "sha512-wQ0b/W4Fr01qtpHlqSqspcj3EhBvimsdh0KlHhH8HRZnMsEa0ea2fTULOXOS9ccQr3om+GcGRk4e+isrZWV8qQ==")
   ("node_modules/playwright-core"
    "https://registry.npmjs.org/playwright-core/-/playwright-core-1.58.2.tgz"
    "sha512-yZkEtftgwS8CsfYo7nm0KE8jsvm6i/PTgVtB8DL726wNf6H2IMsDuxCpJj59KDaxCtSnrWan2AeDqM7JBaultg==")
   ("node_modules/plist"
    "https://registry.npmjs.org/plist/-/plist-5.0.0.tgz"
    "sha512-20N+g1DvMm/DFRbsvER7tT4wDryq0WunK7VMkDaiJcKNapAnUMkTsAnacFYf8n420F4Hf6/hefgmJRkMb1M0fg==")
   ("node_modules/possible-typed-array-names"
    "https://registry.npmjs.org/possible-typed-array-names/-/possible-typed-array-names-1.1.0.tgz"
    "sha512-/+5VFTchJDoVj3bhoqi6UeymcD00DAwb1nJwamzPvHEszJ4FpF6SNNbUbOS8yI56qHzdV8eK0qEfOSiodkTdxg==")
   ("node_modules/process"
    "https://registry.npmjs.org/process/-/process-0.11.10.tgz"
    "sha512-cdGef/drWFoydD1JsMzuFf8100nZl+GT+yacc2bEced5f9Rjk4z+WtFUTBu9PhOi9j/jfmBPu0mMEY4wIdAF8A==")
   ("node_modules/process-warning"
    "https://registry.npmjs.org/process-warning/-/process-warning-5.1.1.tgz"
    "sha512-oCkNVj4OKnKEcocVBcDfiIugN1/cE6rgfT3nCtzeqZPA8+rIxMaQ0xXzIkGP8Gj2qUaP1UR7uhJ1VD8lUCpzCg==")
   ("node_modules/quick-format-unescaped"
    "https://registry.npmjs.org/quick-format-unescaped/-/quick-format-unescaped-4.0.4.tgz"
    "sha512-tYC1Q1hgyRuHgloV/YXs2w15unPVh8qfu/qCTfhTYamaw7fyhumKa2yGpdSo87vY32rIclj+4fWYQXUMs9EHvg==")
   ("node_modules/readable-stream"
    "https://registry.npmjs.org/readable-stream/-/readable-stream-4.8.0.tgz"
    "sha512-2jhTTU3Eilp/2DMT71gbcoqC35eQHasMJH0RHkYxwlxIv3+FR6Y5xAFZIwEGLxKkjZYEFlsiMNIdwUqjK2lLHQ==")
   ("node_modules/real-require"
    "https://registry.npmjs.org/real-require/-/real-require-1.0.0.tgz"
    "sha512-P4nbQYQfePJxRSmY+v/KINxVucm4NF3p3s7pJveMTtom52FR4YGltUQLB8idDXwDDWW+eYrWDFbuzUnjoWHF7g==")
   ("node_modules/require-from-string"
    "https://registry.npmjs.org/require-from-string/-/require-from-string-2.0.2.tgz"
    "sha512-Xf0nWe6RseziFMu+Ap9biiUbmplq6S9/p+7w7YXP/JBHhrUDDUhwa+vANyubuqfZWTveU//DYVGsDG7RKL/vEw==")
   ("node_modules/safe-buffer"
    "https://registry.npmjs.org/safe-buffer/-/safe-buffer-5.2.1.tgz"
    "sha512-rp3So07KcdmmKbGvgaNxQSJr7bGVSVk5S9Eq1F+ppbRo70+YeaDxkw5Dd8NPN+GD6bjnYm2VuPuCXmpuYvmCXQ==")
   ("node_modules/safe-stable-stringify"
    "https://registry.npmjs.org/safe-stable-stringify/-/safe-stable-stringify-2.5.0.tgz"
    "sha512-b3rppTKm9T+PsVCBEOUR46GWI7fdOs00VKZ1+9c1EWDaDMvjQc6tUwuFyIprgGgTcWoVHSKrU8H31ZHA2e0RHA==")
   ("node_modules/semver"
    "https://registry.npmjs.org/semver/-/semver-7.8.5.tgz"
    "sha512-Y7/KDsb8LjooZpwaqGyulO6DQlksgCncchHGk+sZIY4SBvUocMBEFH5Ur1fI4dV+Jvl0w6cjvucaIi40puRioA==")
   ("node_modules/set-function-length"
    "https://registry.npmjs.org/set-function-length/-/set-function-length-1.2.2.tgz"
    "sha512-pgRc4hJ4/sNjWCSS9AmnS40x3bNMDTknHgL5UaMBTMyJnU90EgWh1Rz+MC9eFu4BuN/UwZjKQuY/1v3rM7HMfg==")
   ("node_modules/sha.js"
    "https://registry.npmjs.org/sha.js/-/sha.js-2.4.12.tgz"
    "sha512-8LzC5+bvI45BjpfXU8V5fdU2mfeKiQe1D1gIMn7XUlF3OTUrpdJpPPH4EMAnF0DsHHdSZqCdSss5qCmJKuiO3w==")
   ("node_modules/shebang-command"
    "https://registry.npmjs.org/shebang-command/-/shebang-command-2.0.0.tgz"
    "sha512-kHxr2zZpYtdmrN1qDjrrX/Z1rR1kG8Dx+gkpK1G4eXmvXswmcE1hTWBWYUzlraYw1/yZp6YuDY77YtvbN0dmDA==")
   ("node_modules/shebang-regex"
    "https://registry.npmjs.org/shebang-regex/-/shebang-regex-3.0.0.tgz"
    "sha512-7++dFhtcx3353uBaq8DDR4NuxBetBzC7ZQOhmTQInHEd6bSrXdiEyzCvG07Z44UYdLShWUyXt5M/yhz8ekcb1A==")
   ("node_modules/signal-exit"
    "https://registry.npmjs.org/signal-exit/-/signal-exit-4.1.0.tgz"
    "sha512-bzyZ1e88w9O1iNJbKnOlvYTrWPDl46O1bG0D3XInv+9tkPrxrN8jUUTiFlDkkmKWgn1M6CfIA13SuGqOa9Korw==")
   ("node_modules/simple-concat"
    "https://registry.npmjs.org/simple-concat/-/simple-concat-1.0.1.tgz"
    "sha512-cSFtAPtRhljv69IK0hTVZQ+OfE9nePi/rtJmw5UjHeVyVroEqJXP1sFztKUy1qU+xvz3u/sfYJLa947b7nAN2Q==")
   ("node_modules/simple-get"
    "https://registry.npmjs.org/simple-get/-/simple-get-4.0.1.tgz"
    "sha512-brv7p5WgH0jmQJr1ZDDfKDOSeWWg+OVypG99A/5vYGPqJ6pxiaHLy8nxtFjBA7oMa01ebA9gfh1uMCFqOuXxvA==")
   ("node_modules/sisteransi"
    "https://registry.npmjs.org/sisteransi/-/sisteransi-1.0.5.tgz"
    "sha512-bLGGlR1QxBcynn2d5YmDX4MGjlZvy2MRBDRNHLJ8VI6l6+9FUiyTFNJ0IveOSP0bcXgVDPRcfGqA0pjaqUpfVg==")
   ("node_modules/smol-toml"
    "https://registry.npmjs.org/smol-toml/-/smol-toml-1.9.0.tgz"
    "sha512-hpd+HLON7HdZXqYchMM/+LaTTbdK0AU3NngIJ4KVyWbY9bfQqdL9cD+4yf6dUoU2Ap4VsU0JkQi6FxAI1B2mXQ==")
   ("node_modules/sonic-boom"
    "https://registry.npmjs.org/sonic-boom/-/sonic-boom-4.2.1.tgz"
    "sha512-w6AxtubXa2wTXAUsZMMWERrsIRAdrK0Sc+FUytWvYAhBJLyuI4llrMIC1DtlNSdI99EI86KZum2MMq3EAZlF9Q==")
   ("node_modules/split2"
    "https://registry.npmjs.org/split2/-/split2-4.2.0.tgz"
    "sha512-UcjcJOWknrNkF6PLX83qcHM6KHgVKNkV62Y8a5uYDVv9ydGQVwAHMKqHdJje1VTWpljG0WYpCDhrCdAOYH4TWg==")
   ("node_modules/stream-chain"
    "https://registry.npmjs.org/stream-chain/-/stream-chain-4.2.6.tgz"
    "sha512-1zeJ8CrtJfmiba26ui8jXkq/xLRFvhzkdH02D5QLO9Cnovgeb28IJxg88DdraWnjnkbOol/++uIAybJbJhk7ig==")
   ("node_modules/stream-json"
    "https://registry.npmjs.org/stream-json/-/stream-json-3.7.0.tgz"
    "sha512-rCSBdcBP/bPk6T8QFcxAj1MSzAuc5i49cYW6IE7sYObNEPccBJIUiL6fU9c9BWt40aJK0siVynLX7lWaW8alXw==")
   ("node_modules/string_decoder"
    "https://registry.npmjs.org/string_decoder/-/string_decoder-1.3.0.tgz"
    "sha512-hkRX8U1WjJFd8LsDJ2yQ/wWWxaopEsABU1XfkM8A+j0+85JAGppt16cr1Whg6KIbb4okU6Mql6BOj+uup/wKeA==")
   ("node_modules/thread-stream"
    "https://registry.npmjs.org/thread-stream/-/thread-stream-4.2.0.tgz"
    "sha512-e2zZ96wSChazBsbENf/Pcm/4swHt2cEKQ92rhUjkL9GCKiTDJIaTBenjE/m9DXi0QBmTMDkFDdOomUy20A1tDQ==")
   ("node_modules/to-buffer"
    "https://registry.npmjs.org/to-buffer/-/to-buffer-1.2.2.tgz"
    "sha512-db0E3UJjcFhpDhAF4tLo03oli3pwl3dbnzXOUIlRKrp+ldk/VUxzpWYZENsw2SZiuBjHAk7DfB0VU7NKdpb6sw==")
   ("node_modules/tokenx"
    "https://registry.npmjs.org/tokenx/-/tokenx-1.6.0.tgz"
    "sha512-CKTjk345ajvBAUp5xUI9a5KKN0zU0lBueVHQbCskH1Hp6WkUKsPW2qGCYNs0pxNyfzxfo+IIjdt2W4sMbw/qBw==")
   ("node_modules/typed-array-buffer"
    "https://registry.npmjs.org/typed-array-buffer/-/typed-array-buffer-1.0.3.tgz"
    "sha512-nAYYwfY3qnzX30IkA6AQZjVbtK6duGontcQm1WSG1MD94YLqK0515GNApXkoxKOWMusVssAHWLh9SeaoefYFGw==")
   ("node_modules/which"
    "https://registry.npmjs.org/which/-/which-2.0.2.tgz"
    "sha512-BLI3Tl1TW3Pvl70l3yq3Y64i+awpwXqsGBYWkkqMtnbXgrMD+yj7rhW0kuEDxzJaYXGjEW5ogapKNMEKNMjibA==")
   ("node_modules/which-typed-array"
    "https://registry.npmjs.org/which-typed-array/-/which-typed-array-1.1.24.tgz"
    "sha512-wk4Mf4pR5mRP7eYuuTBCIQ9d0ud2Fv2jRLQpfgnRjbOxAFHmjKFValgTpitVKzJJS8ajnYQV2Du1SZ8j6b/EUQ==")
   ("node_modules/wrappy"
    "https://registry.npmjs.org/wrappy/-/wrappy-1.0.2.tgz"
    "sha512-l4Sp/DRseor9wL6EvV2+TuQn63dMkPjZ/sp9XkghTEbV9KlPS1xUsZ3u7/IQO4wxtcFB4bgpQPRcR3QCvezPcQ==")
   ("node_modules/write-file-atomic"
    "https://registry.npmjs.org/write-file-atomic/-/write-file-atomic-7.0.0.tgz"
    "sha512-YnlPC6JqnZl6aO4uRc+dx5PHguiR9S6WeoLtpxNT9wIG+BDya7ZNE1q7KOjVgaA73hKhKLpVPgJ5QA9THQ5BRg==")
   ("node_modules/ws"
    "https://registry.npmjs.org/ws/-/ws-8.21.0.tgz"
    "sha512-Vsp28b7DRcimFQvrqu2Wek3z1iYxDCWqHYB8Qsnk/S4RfaCQzPGPyBNuVjJV3cd6UiKtUtp6sNM77gWvzcCH+g==")
   ("node_modules/xmlbuilder"
    "https://registry.npmjs.org/xmlbuilder/-/xmlbuilder-15.1.1.tgz"
    "sha512-yMqGBqtXyeN1e3TGYvgNgDVZ3j84W4cwkOXQswghol6APgZWaff9lnbvN7MHYJOiXsvGPXtjTYJEiC9J2wv9Eg==")
   ("node_modules/yaml"
    "https://registry.npmjs.org/yaml/-/yaml-2.9.0.tgz"
    "sha512-2AvhNX3mb8zd6Zy7INTtSpl1F15HW6Wnqj0srWlkKLcpYl/gMIMJiyuGq2KeI2YFxUPjdlB+3Lc10seMLtL4cA==")
   ("node_modules/zod"
    "https://registry.npmjs.org/zod/-/zod-4.4.3.tgz"
    "sha512-ytENFjIJFl2UwYglde2jchW2Hwm4GJFLDiSXWdTrJQBIN9Fcyp7n4DhxJEiWNAJMV1/BqWfW/kkg71UDcHJyTQ==")))

(define (lock-origin url integrity)
  (origin
    (method url-fetch)
    (uri url)
    (hash (content-hash (base64-decode (substring integrity 7)) sha512))))

(define-public rea
  (package
    (name "rea")
    (version "6.4.0")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://registry.npmjs.org/rea-agents/-/rea-agents-"
                           version ".tgz"))
       (sha256
        (base32 "1f5r3lwjixx8z5jx3fj3br3av8mlwrnc6xd9shigaxfvp021dssr"))))
    (build-system copy-build-system)
    (arguments
     (list
      #:strip-binaries? #f
      #:validate-runpath? #f
      #:install-plan #~'(("." "share/rea/node_modules/rea-agents"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'guix-host
            (lambda _
              (substitute* "dist/application/DoctorDiagnostics.js"
                (("linuxDistribution\\?\\.supported === true")
                 "(linuxDistribution?.supported === true || linuxDistribution?.id === \"guix\")"))
              (substitute* "dist/application/SupportedClients.js"
                (("configPath: \\(context\\) => join\\(claudeCodeConfigDirectory\\(context\\), \"\\.claude\\.json\"\\)," all)
                 (string-append
                  all
                  "\n        configPaths: ({ home, env }) => [join(env.XDG_CONFIG_HOME || join(home, \".config\"), \"claude-code\", \"mcp.json\")],"))
                (("configPath: \\(context\\) => join\\(qwenCodeDirectory\\(context\\), \"settings\\.json\"\\)," all)
                 (string-append
                  all
                  "\n        configPaths: ({ home, env }) => [join(env.XDG_CONFIG_HOME || join(home, \".config\"), \"qwen-code\", \"settings.json\")],")))))
          (add-after 'install 'install-dependencies
            (lambda _
              (for-each
               (lambda (entry)
                 (let ((dir (string-append #$output "/share/rea/" (car entry))))
                   (mkdir-p dir)
                   (invoke "tar" "xzf" (cdr entry) "-C" dir
                           "--strip-components=1" "--no-same-owner")))
               (list #$@(map (lambda (entry)
                               #~(cons #$(car entry)
                                       #$(lock-origin (cadr entry) (caddr entry))))
                             %rea-lock)))))
          (add-after 'install-dependencies 'write-wrapper
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((wrapper (string-append #$output "/bin/rea")))
                (mkdir-p (dirname wrapper))
                (call-with-output-file wrapper
                  (lambda (port)
                    (format port "#!~a
export GHIDRA_INSTALL_DIR=~a/share/ghidra
export JAVA_HOME=~a
exec ~a ~a/share/rea/node_modules/rea-agents/scripts/rea.mjs \"$@\"~%"
                            (search-input-file inputs "bin/bash")
                            #$(this-package-input "ghidra")
                            (dirname (dirname (search-input-file inputs "bin/javac")))
                            (search-input-file inputs "bin/node")
                            #$output)))
                (chmod wrapper #o555)))))))
    (inputs (list bash-minimal node-24 ghidra `(,openjdk21 "jdk")))
    (home-page "https://github.com/morluto/rea")
    (synopsis "Reverse engineering for coding agents")
    (description "REA's CLI and MCP server, with Ghidra as its analysis engine.")
    (license license:expat)))
