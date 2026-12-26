---
name: dots
description: How a dots machine is declared and how a change to it gets applied - site.scm declares machines, users and desktops; dispatch on (user, machine); desktop components as define-component forms; themes, agents, MCP servers, local models, crash capture; build and diff before the user applies. Use for any change to this machine, its desktop, packages, services, kernel, udev, agents or anything "in dots".
---

# dots

Dots is a Guix framework written in Guile with GOOPS. Each site supplies its own machines, accounts, policies and optional channels. Everything about a machine is declared, and a change is a new generation that the user applies and can roll back. The checkout is usually `~/dots`.

Use these sources to check the site:
- `reference.md` is rendered from the configuration at every home build. It lists the machines, each desktop's roles, and every question with the classes that answer it. Read it instead of guessing.
- `notes.md`, when it exists, is the user's own: their conventions, machines and habits. It overrides anything general here.
- The `dots` MCP server reads the checkout, including uncommitted edits. Use `explain` with a role, package, profile, class or configuration path to trace a choice and its source. The installed `dots-home explain NAME` reads the home generation's snapshot. From the checkout, `bin/dots explain NAME` reads current declarations.

The MCP snapshot tool reads a built Home by its generation store path and optional topic name. Use it for historical comparisons. The editable site is executable Scheme. Ask before trusting a new site. Inspect actual dispatch using method-chain in guix repl.

## Applying changes

The user applies changes. An agent edits, builds and reports; it never reconfigures.
- Changes to Home cover packages, desktop components, configuration and user services. System changes include kernel, system services and accounts. Use the site's documented update commands.
- Commit only when the user asks, and stage named paths only: the user edits the same tree.

## A new person

For a site with `site.scm`, use the framework's `bin/dots` from that directory or set `DOTS_SITE`. Only the site declaration is required. The CLI passes a selector to Guix with `-e`. Use `dots build home` for a build or `dots container -- COMMAND` for an isolated check. The user can run `dots update-home` for the first switch.

For a new site, run `dots init --site DIR --from ./dots --user LOGIN --host HOST --preview`. Relative inputs resolve under DIR. Use `--desktop` for the default desktop, alone or with `--from`. Omit `--preview` to write only `DIR/site.scm`. The final expression of `site.scm` is a `(site #:machines ...)` value. Inspect with `dots explain NAME`, or `dots mcp` from that directory. New starter generations install `dots-home` for snapshot queries. Check a site's notes for local wrappers and optional load paths.

Use `dots build vm --example --run` to boot the public example. Use `dots build vm --host HOST --user LOGIN --run` for a specific site. Add `--serial` for a headless guest, or omit `--run` for a build only.

## Where things live

- A site declares machines in `site.scm`.
- Per-machine differences are a `define-method` on that machine's class, usually `(append (next-method) ...)`. Never test the hostname.
- User generics (`user-packages`, `user-services`, `user-desktop`, `user-groups`, `user-environment`) dispatch on `(user, machine)`; see `src/dots/site/user.scm`.
- `src/dots/site/machine.scm`: `<machine>`, `<workstation>`, `<guest>`, the `machine-*` generics and `machine->operating-system`. A workstation collects its users' desktop PAM and `/etc` files and installs crash capture.
- `src/dots/component.scm`: the roles (`<compositor> <bar> <picker> <terminal> <editor> <notifier> <lock> <idle> <wallpaper> <toolkit> <agent>`), the `component-*` questions, and `define-component`.
- `src/dots/desktop.scm`: the `desktop` record (role lists with the primary first, plus `theme`, `themes`, `mcp-servers`, `skills`, `instructions`, `models`).
- `src/dots/desktop/`: one file per desktop program. `src/dots/component/agent/`: agents, MCP servers, usage readers, local models.
- `src/dots/site/services/hardening.scm` (sysctls, kernel arguments, module blacklist, `open` for firewall rules), `src/dots/site/services/crash.scm`, `src/dots/desktop/theme/`, `src/dots/packages/` (the dots channel).
- `skills/`: optional agent skills. `mcp/`: the dots MCP server scripts. Both stay outside `src/`: guix loads everything under a `-L` directory as a module, so a script there would run during every build.

## Components

A component is one `define-component` form: `(define-component niri <compositor> (launch (c) "niri --session") (config-files (c desktop) ...))`.
- Each clause names a question without its `component-` prefix and takes the question's own arguments.
- A wrong count, an unknown question, or a question answered twice fails at expansion.
- `#:name` sets the component name when it differs from the variable (`claude-code` is `claude`). `#:slots` adds slots.
- Add a question to `define-questions` in `src/dots/component.scm`. The signature, docstring and default body define its exported generic, default method and arity check.
- A session can be a compositor or an integrated desktop environment. Query `desktop-provider` with the role and `#:session` to see which object implements it. The `provides` clause declares built-in roles. Install and start a multi-role provider once.
- In `define-desktop`, `(editor emacs vim)` selects Emacs with Vim installed. `(inherit parent)` comes first. The plural spelling `(editors expression)` accepts a computed list. Both preserve the declaration and source location through inheritance.
- Use `(uses (c desktop) ...)` for actions. Each entry is a list of role symbol, location label and command or `#f`. Use the same entries to generate bindings and controls.
- New behaviour is a slot or a method, never a value hardcoded where it is used.

A role list has one primary followed by optional installed alternatives. There is no failover between programs.
- Use `packages` and `install-services` for installation. Only primaries contribute `services` for running daemons. Each component keeps its files.
- Use `(session-start compositor component desktop)` in `(dots desktop)` to specialize startup for a pair, and `(open-editor editor terminal)` for a graphical launch. These are ordinary GOOPS methods outside `define-component`. The terminal can be #f.
- Render compositor settings in the context returned by `(desktop-for-session desktop compositor)`. The MCP `component` report shows potential commands for each pair. A static session such as Sway can ignore these.

## Commands

Use `dots commands` to see a site and `dots-home commands` to see a generation. Both accept `--json`. The MCP `commands` tool inspects the site. A native-only operation has no external entry point. For a shell command, check `dots-home run --dry-run NAME` before invocation. The old `intents` listing remains available.

The baseline desktop supplies a built-in Emacs welcome through the Guix profile. Use `(editor vanilla-emacs)` for plain Emacs. The starter skips existing init files. Explicit Home updates check for unmanaged init files before installing a site init.

## Desktop help

- `dots explain Mod+E` traces a generated Niri shortcut. `bindings` provides chord and action pairs from the same nodes used for rendering.
- The example Harbor bar opens help with `?`. The full session uses Super+F1. Inside help, Ctrl+H followed by k, w, p or h selects keys, widgets, windows or all topics. Inspect a bar icon by clicking it with help open.
- `src/dots/desktop/session/harbor-help.lisp` reads `.local/share/dots/help.sexp` with reader evaluation disabled. Test both configurations against a candidate Home containing Harbor with `sh tests/harbor-help.sh STORE-PATH`.

## Themes

- A desktop's `theme` is the default; `themes` lists the others built beside it.
- Every theme's files are in the generation under `~/.local/share/dots/themes/NAME`. The `~/.config` entries that differ between themes point through `~/.local/state/dots/theme`.
- `dots-theme NAME` repoints that link and runs the theme's `retint`: each primary's `component-retint`, which defaults to its reload command.
- The choice is state: a reconfigure keeps it unless that theme is no longer declared.

## Modes

- A desktop declares modes with required traits, optional traits and remaps. Use dots-mode enable NAME and dots-mode disable NAME. Shared effects last until the last mode releases them. An unsupported required trait blocks the mode in that session. Only missing optional providers are skipped.
- Standalone user remaps are Shepherd services. Use dots-home run start-remap -- NAME or stop-remap. The older profile syntax and exclusive dots-profile selection still work.
- Return a `mode-effect` from `(dots desktop profile base)` with `check`, `enter` and `leave` shell commands. The read-only check exits 0 for active, 1 for absent and 2 or higher for unknown. Set `session-local?` for processes the compositor starts afresh on login.
- `dots-profile --status` inspects the selected profile. `dots-profile --reconcile` reapplies missing effects. Re-selecting a profile also reconciles. Login returns to default. Switching uses a lock, verifies commands and attempts rollback on failure.
- The runtime keeps the selection and names of changes it made in one file per display under `$XDG_RUNTIME_DIR`. Guix Home installs the switcher and Shepherd manages the remap service. Switch back to default before removing a profile or its handlers. Use `guix repl tests/profile.scm` for isolated tests.

## Agents

- Use `#:agents (list claude-code) #:agent-tools (site-tools)` on a user with or without a desktop. The first agent is the default for desktop shortcuts. Select a subset with `(agent qwen-code #:servers '() #:skills '() #:models '("small"))`. The adapters render the supported resources selected for each client. These choices configure clients and confer no isolation.
- Ask `explain` about a model, skill or server by name to check which clients use it. Use `plan-command` with name, value and session to validate a request. Only the local `dots-home run NAME -- VALUE` runs the command.
- A new server is an `mcp-server` value, never hand-written JSON. A new agent is a `define-component` on `<agent>` that answers `config-files`/`home-files`/`etc-files`, plus `usage` (reading its own local logs) and `ask` (how to start it with a prompt).
- `dots-agents [DAYS]` prints sessions, tokens and limits per agent, and writes `$XDG_STATE_HOME/dots/agents.lisp`.
- A `model` record becomes a `model-NAME` shepherd service running llama-server (`herd start model-NAME`), and a provider entry for the agents that take one.
- On systems with crash capture enabled the kernel pipes every core to `/etc/dots/crash-handler`. It keeps the core under `/var/lib/dots/crashes/UID` and raises an Activity record. `dots-crash` lists the crashes; `dots-crash ID` hands one to the default agent with the `diagnose-crash` skill.
