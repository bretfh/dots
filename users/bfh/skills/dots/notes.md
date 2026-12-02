# bfh's notes

- Checkout `~/dots`, branch `main`. bfh edits it continuously.
- Applying: `update-home` and `update-system` come from `user-environment` in `users/bfh.scm`; they add the Harbor `-L` (`${HARBOR:-~/git/cl/harbor}/guix`). bfh runs both. Agents never run them, and never hand-roll a raw `guix ... -L src` line: it drops the Harbor `-L` and isn't how these machines are built.
- Machines: `<bfh-workstation>` holds `<framework>` (mini-ITX desktop) and `<arraniz>`; `<lab-guest>` holds `<builder>` and `<media>`, which are deployed with `fleet.scm`.
- Desktops: `default-desktop`, and `framework-desktop` (Harbor theme with ef-dream beside it, codex, the 3dpipeline server, the local Qwen model). `bfh-desktop` adds the dots server and the skills.

## Steam / games (nonguix `steam`)

- Steam runs in a guix container whose home is **`~/.local/share/guix-sandbox-home`**, so the Steam tree is `~/.local/share/guix-sandbox-home/.local/share/Steam` (compatdata, logs, common).
- A file Steam must open (an installer, an exe) has to be under that sandbox home. Inside the container that directory appears as `/home/bfh`. Extra host paths go in `GUIX_SANDBOX_EXTRA_SHARES`.
- The container already passes `/dev/ntsync`, `/dev/dri` and `/dev/input` through. framework loads `ntsync` with a `60-ntsync.rules` (0666) udev rule in `machine-services (m <framework>)`.
- Logs: `logs/console_log.txt` and `logs/compat_log.txt` under the Steam tree.
- Non-Steam Windows apps are **guix packages, not Steam shortcuts**. `src/dots/packages/battlenet.scm` shows the pattern:
  - `ge-proton` is pinned as a fixed-output tarball, and the installer as an origin.
  - A `nonguix-container` that `inherit`s `(steam-container-for mesa)` runs a script calling `proton run`, with the prefix at `$HOME/Games/<app>` inside the sandbox home.
  - A `.desktop` file claims the app's URL schemes (Battle.net: `battlenet:`, `blizzard:`), so host Chrome hands OAuth redirects back into the prefix.
  - Read the app's own logs in the prefix (`drive_c/users/steamuser/AppData/Local/...`) before guessing.
