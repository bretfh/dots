---
name: dots
description: How bfh's ~/dots Guix config works and how changes to it get applied - users/bfh.scm as the one place machines, users and desktops are declared, the update-home / update-system aliases (he runs them; I never build or reconfigure), per-machine dispatch on (user, machine), desktop components, and the Steam guix sandbox home. Use for any change to his machines, desktop, lock/idle, packages, services, kernel modules, udev, or anything "in dots" or "on framework/arraniz".
---

# dots

Repo `~/dots`, branch `main`. Guile + GOOPS over Guix, with nonguix. He edits it continuously, so stage named paths only and don't commit unless he asks.

## Applying changes

These aliases come from `user-environment` in `users/bfh.scm`. They are the only way dots gets applied:

- `update-home` applies `home.scm`. It covers packages, desktop components, config files and shells.
- `update-system` applies `system.scm` with sudo. It covers kernel, modules, udev, system services, firewall and users/groups.

Rules:
- **He runs `update-system`.** I never run `guix system build`, `build -d` or `reconfigure` to "check" an edit, and I never hand-roll a raw `guix ... -L src` line. A raw line drops the sill `-L` and isn't how his machine is built.
- **I never run `update-home` either**, unless he says to in that conversation. I build with `guix home build` to check, then tell him which alias it needs.
- In my reply, say which alias the change needs. Anything returned by a `user-*` method is home; anything returned by a `machine-*` method is system.

## Where things live

- `users/bfh.scm`: everything specific to him.
  - Machine classes: `<bfh-workstation>` holds `<framework>` (mini-ITX desktop) and `<arraniz>`; `<lab-guest>` holds `<builder>` and `<media>`.
  - The user: `<bfh>`.
  - The desktops: `default-desktop` and `framework-desktop`.
  - The `machines` list.
- Per-machine changes are a `define-method` specialised on that machine class, usually `(append (next-method) ...)`. For example, framework-only packages go in `user-packages (u <bfh>) (m <framework>)`, and framework system services go in `machine-services (m <framework>)`. Never `if`/`case` on hostname.
- Every user generic takes the machine: `user-packages`, `user-services`, `user-desktop`, `user-groups` and `user-environment` dispatch on `(u, m)` (see `src/dots/user.scm`).
- `src/dots/machine.scm`: `<machine>`/`<workstation>`/`<guest>` and the `machine-*` generics, ending in `machine->operating-system`. Workstations get the nonguix `linux` kernel.
- `src/dots/core.scm`: desktop component roles (`<compositor> <bar> <lock> <idle> <wallpaper>` and so on) and the `component-*` generics.
- `src/dots/desktop.scm`: the `desktop` record, which says which components fill each role.
- `src/dots/home/services/<x>.scm`: one file per component (niri, sway, gtklock, swayidle, waybar, eww, sill, mako ...). New behaviour is a slot or method on the component class, never a hardcoded value. For example, swayidle's `#:timeout` slot is set per desktop with `(make <swayidle> #:name 'swayidle #:timeout N)`.
- `src/dots/hardening.scm`: sysctls, kernel arguments, the module blacklist, and `open` for firewall rules (`machine-firewall`).
- `src/dots/packages/`: his own packages, which form the `bfh-dots` channel.
- `mcp/`: the dots MCP server scripts. They stay outside `src/`: guix loads everything under a `-L` dir as a module, and a script there runs inside `update-home`.
- Entry files: `system.scm`, `home.scm`, `fleet.scm` (guix deploy to the lab guests) and `sill-vm.scm`. Each one just calls `(dots site)` on `machines`.
- `users/bfh/<app>/`: raw config assets that get copied into `~/.config`.

## What is declared now

`reference.md` beside this file is rendered from the GOOPS objects at every home build: machines and their class chains, each desktop's roles (primary first), theme, MCP servers and skills, every question in `(dots core)` with the classes that answer it, and what each component answers. Read it instead of guessing which program fills a role.

The `dots` MCP server answers the same questions against the checkout as it is on disk, including uncommitted edits: `machines`, `desktop`, `component` (with the text of every file it generates), `question`. To check an edit, `build` it, then `diff` the returned generation against the active one, or run a command in it with `try`. None of them apply anything; he still runs `update-home` / `update-system`.

## Components

A component is one `define-component` form: `(define-component niri <compositor> (launch (c) "niri --session") (config-files (c desktop) ...))`. Each clause names a question from `(dots core)` without its `component-` prefix and takes the same arguments as the question. A wrong count, an unknown question or a question answered twice fails at expansion, so a method can no longer silently miss its generic. `#:name` sets the component name when it differs from the variable (`claude-code` is `claude`), and `#:slots` adds slots (`swayidle`'s timeout). A new question is a generic with a default in `core.scm` plus one entry in `%question-arity`; core checks the table against the generics when it loads.

## Themes

A desktop's `theme` is the default and `themes` lists the others built beside it. Every theme's files are in the generation under `~/.local/share/dots/themes/NAME`, and the `~/.config` entries that differ between themes point through `~/.local/state/dots/theme`. `dots-theme NAME` repoints that link and runs the theme's `retint` (each primary's `component-retint`, which defaults to its reload). The choice is state: `update-home` keeps it unless the theme is no longer declared.

## Agents

Agents are the `agents` role: `claude`, `qwen`, `codex` (framework). They all read the desktop's `mcp-servers`, `skills` and `instructions`; each renders them in its own format (`src/dots/agent/`). A new server is an `mcp-server` value in `src/dots/agent/servers.scm` added to a desktop, never JSON written by hand. Codex's file is `/etc/codex/config.toml`, so a server change needs `update-system` as well.

## Steam / games (nonguix `steam`)

- Steam runs in a guix container whose home is **`~/.local/share/guix-sandbox-home`**, so the Steam tree is `~/.local/share/guix-sandbox-home/.local/share/Steam` (compatdata, logs, common).
- A file Steam must open (an installer, an exe) has to be under that sandbox home. Inside the container that directory appears as `/home/bfh`. Extra host paths go in `GUIX_SANDBOX_EXTRA_SHARES`.
- The container already passes `/dev/ntsync`, `/dev/dri` and `/dev/input` through.
- framework loads `ntsync` with a `60-ntsync.rules` (0666) udev rule in `machine-services (m <framework>)`.
- Logs: `logs/console_log.txt` and `logs/compat_log.txt` under the Steam tree.
- Non-Steam Windows apps are **guix packages, not Steam shortcuts**. `src/dots/packages/battlenet.scm` shows the pattern:
  - `ge-proton` is pinned as a fixed-output tarball.
  - The installer is pinned as an origin.
  - A `nonguix-container` that `inherit`s `(steam-container-for mesa)` runs a script calling `proton run`, with the prefix at `$HOME/Games/<app>` inside the sandbox home.
  - A `.desktop` file claims the app's URL schemes (Battle.net: `battlenet:`, `blizzard:`), so host Chrome hands OAuth (Google sign-in) redirects back into the prefix.
  - Read the app's own logs in the prefix (`drive_c/users/steamuser/AppData/Local/...`) before guessing.
