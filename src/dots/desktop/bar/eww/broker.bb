;; The Eww listener owns this process. It inherits the display and IPC
;; sockets from the selected session. No user-wide daemon or listening port.
(require '[babashka.process :as p]
         '[cheshire.core :as json]
         '[clojure.string :as str]
         '[clojure.java.io :as io])

(defn sh [& args]
  (try
    (let [{:keys [exit out]} (apply p/sh {:extra-env {"LC_ALL" "C"}} args)]
      (when (zero? exit) (str/trim out)))
    (catch Exception _ nil)))

(defn query [& args]
  (some-> (apply sh args) (json/parse-string true)))

;; Keep strings from user-controlled network and window names out of
;; shell source. Buttons use numeric window IDs or URL-safe base64 tokens.
(defn token [s]
  (.encodeToString (java.util.Base64/getUrlEncoder) (.getBytes s "UTF-8")))

(defn decode [s]
  (String. (.decode (java.util.Base64/getUrlDecoder) s) "UTF-8"))

(def session
  (cond (System/getenv "NIRI_SOCKET") :niri
        (System/getenv "SWAYSOCK") :sway
        (and (System/getenv "DISPLAY") (not (System/getenv "WAYLAND_DISPLAY"))) :x11
        :else :other))

(defmulti desktop (constantly session))
(defmulti focus (fn [_ _] session))

(defmethod desktop :niri []
  (let [windows (query "niri" "msg" "--json" "windows")]
    {:niri true
     :workspaces (->> (query "niri" "msg" "--json" "workspaces")
                      (sort-by :idx)
                      (mapv #(assoc (select-keys % [:idx :is_focused]) :id (:idx %))))
     :windows (mapv #(select-keys % [:id :title]) windows)
     :title (:title (some #(when (:is_focused %) %) windows))}))

(defmethod focus :niri [kind id]
  (case kind
    "workspace" (sh "niri" "msg" "action" "focus-workspace" id)
    "window"    (sh "niri" "msg" "action" "focus-window" "--id" id)
    "overview"  (sh "niri" "msg" "action" "toggle-overview")))

(defn sway-state [workspaces root]
  (let [nodes (tree-seq map? #(concat (:nodes %) (:floating_nodes %)) root)
        windows (filter #(or (:app_id %) (:window %)) nodes)]
    {:workspaces (mapv (fn [ws] {:idx (:name ws) :id (:id ws) :is_focused (:focused ws)})
                       workspaces)
     :windows (mapv (fn [w] {:id (:id w) :title (:name w)}) windows)
     :title (:name (some #(when (:focused %) %) windows))}))

(defmethod desktop :sway []
  (sway-state (query "swaymsg" "-r" "-t" "get_workspaces")
              (query "swaymsg" "-r" "-t" "get_tree")))

(defmethod focus :sway [kind id]
  (case kind
    "workspace" (when-let [ws (some #(when (= id (str (:id %))) %)
                                    (query "swaymsg" "-r" "-t" "get_workspaces"))]
                  (sh "swaymsg" "workspace" (json/generate-string (:name ws))))
    "window"    (sh "swaymsg" (str "[con_id=" id "] focus"))
    "overview"  (sh "eww" "open" "--toggle" "windows")))

;; StumpWM publishes EWMH desktop properties. An X11 WM without them
;; still gets the rest of the bar, with unsupported controls hidden.
(defmethod desktop :x11 []
  (let [current (sh "xdotool" "get_desktop")
        n (parse-long (or (sh "xdotool" "get_num_desktops") "0"))
        ids (re-seq #"0x[0-9a-fA-F]+" (or (sh "xprop" "-root" "_NET_CLIENT_LIST") ""))]
    {:workspaces (mapv (fn [i] {:idx (inc i) :id i :is_focused (= current (str i))}) (range n))
     :windows (mapv (fn [win] {:id (Long/decode win)
                               :title (sh "xdotool" "getwindowname" win)}) ids)
     :title (sh "xdotool" "getactivewindow" "getwindowname")}))

(defmethod focus :x11 [kind id]
  (case kind
    "workspace" (sh "xdotool" "set_desktop" id)
    "window"    (sh "xdotool" "windowactivate" id)
    "overview"  (sh "eww" "open" "--toggle" "windows")))

(defmethod desktop :default [] {})
(defmethod focus :default [_ _] nil)

(defn temp []
  (let [read-temp (fn [f] (try (parse-long (str/trim (slurp f))) (catch Exception _ nil)))
        sensors (for [dir (.listFiles (io/file "/sys/class/hwmon"))
                      f (.listFiles dir)
                      :when (re-matches #"temp\d+_input" (.getName f))] f)]
    (quot (reduce max 0 (keep read-temp sensors)) 1000)))

(defn brightness []
  (if-let [d (first (.listFiles (io/file "/sys/class/backlight")))]
    (let [value #(parse-long (str/trim (slurp (io/file d %))))]
      (quot (* 100 (value "brightness")) (value "max_brightness")))
    (when-let [[_ v m] (re-find #"C\s+(\d+)\s+(\d+)" (or (sh "ddcutil" "getvcp" "10" "--brief") ""))]
      (quot (* 100 (parse-long v)) (parse-long m)))))

(defn system-state []
  (let [audio (or (sh "wpctl" "get-volume" "@DEFAULT_AUDIO_SINK@") "")
        net (or (sh "nmcli" "-t" "-e" "no" "-f" "TYPE,STATE,CONNECTION" "device" "status") "")]
    {:net (or (second (re-find #"(?m)^(?:wifi|ethernet):connected:(.+)$" net)) "")
     :vol (Math/round (* 100 (Double/parseDouble (or (re-find #"[0-9.]+" audio) "0"))))
     :muted (str/includes? audio "MUTED")
     :temp (temp)}))

(defn sinks []
  (let [default (sh "pactl" "get-default-sink")]
    (mapv (fn [s] {:id (:index s) :desc (:description s) :default (= default (:name s))})
          (query "pactl" "-f" "json" "list" "sinks"))))

(defn networks []
  ;; Keep the SSID last so embedded colons are data.
  (let [raw (sh "nmcli" "-t" "-e" "no" "-f" "IN-USE,SECURITY,SIGNAL,SSID"
                "device" "wifi" "list" "--rescan" "auto")]
    (->> (str/split-lines (or raw ""))
         (keep (fn [row]
                 (let [[active security signal ssid] (str/split row #":" 4)
                       strength (or (some-> signal parse-long) 0)]
                   (when-not (str/blank? ssid)
                     {:id (token ssid) :ssid ssid :in_use (= "*" active)
                      :secure (not (#{"--" ""} security))
                      :sig (cond (>= strength 66) "hi" (>= strength 40) "mid" :else "lo")}))))
         (sort-by (juxt (complement :in_use) :ssid))
         (partition-by :ssid)
         (mapv first))))

(defn mmss [s]
  (let [s (int (or s 0))] (format "%d:%02d" (quot s 60) (rem s 60))))

(defn media []
  (let [metadata (sh "playerctl" "metadata" "--format"
                     "{{status}}\n{{title}}\n{{artist}}\n{{mpris:length}}\n{{position}}")
        [status title artist duration position] (str/split-lines (or metadata ""))
        seconds #(quot (or (some-> % parse-long) 0) 1000000)]
    {:status (if (str/blank? status) "Stopped" status)
     :title (or title "") :artist (or artist "")
     :length (seconds duration) :pos (seconds position)
     :posStr (mmss (seconds position)) :lenStr (mmss (seconds duration))}))

(defn emit-loop [interval f]
  (loop [last-value nil]
    (let [value (try (f) (catch Exception e
                           (binding [*out* *err*] (println (ex-message e))) nil))]
      (when (and value (not= value last-value))
        (println (json/generate-string value))
        (flush))
      (Thread/sleep interval)
      (recur (or value last-value)))))

(defn main [[cmd arg]]
  (case cmd
    "desktop" (emit-loop 850 desktop)
    "system" (emit-loop 2000 system-state)
    "brightness" (emit-loop 15000 brightness)
    "media" (emit-loop 1000 media)
    "wifi" (emit-loop 15000 networks)
    "sinks" (emit-loop 2000 sinks)
    "connect" (sh "nmcli" "device" "wifi" "connect" (decode arg))
    "disconnect" (sh "nmcli" "connection" "down" (decode arg))
    "forget" (sh "nmcli" "connection" "delete" (decode arg))
    "overview" (focus cmd nil)
    ("workspace" "window") (when (re-matches #"\d+" arg) (focus cmd arg))))

(when (= *file* (System/getProperty "babashka.file"))
  (main *command-line-args*))
