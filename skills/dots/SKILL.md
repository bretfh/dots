---
name: dots
description: How a dots machine is declared and how a change to it gets applied - users/NAME.scm declares a person's machines, user and desktops; dispatch on (user, machine); desktop components as define-component forms; themes, agents, MCP servers, local models, crash capture; build and diff before the user applies. Use for any change to this machine, its desktop, packages, services, kernel, udev, agents or anything "in dots".
---

# dots

dots is a Guix system and home configuration written in Guile with GOOPS, plus nonguix. Everything about a machine is declared, and a change is a new generation that the user applies and can roll back. The checkout is usually `~/dots`.

Three files sit beside this one:
- `reference.md` is rendered from the configuration at every home build. It lists the machines, each desktop's roles, and every question with the classes that answer it. Read it instead of guessing.
- `notes.md`, when it exists, is the user's own: their conventions, machines and habits. It overrides anything general here.
- The `dots` MCP server answers the same questions about the checkout as it is on disk, uncommitted edits included.

## Applying changes

The user applies changes. An agent edits, builds and reports; it never reconfigures.
- Home (packages, desktop components, config files, shells, agents) is `guix home reconfigure home.scm`. System (kernel, modules, udev, system services, firewall, users, `/etc`) is `guix system reconfigure system.scm`. A user's file may wrap both under its own names (see `notes.md`).
- To check an edit, use the MCP `build` tool (or `guix home build` with the same `-L` flags the user's wrapper passes). Then `diff` the result against the active generation, or run a command inside it with `try`. Never run a system build or reconfigure to "check".
- In the reply, say which one the change needs. Whatever a `user-*` method returns is home. Whatever a `machine-*` method or a component's `etc-files` returns is system.
- Commit only when the user asks, and stage named paths only: the user edits the same tree.

## Where things live

- `users/NAME.scm`: one person's machines, user class, desktops and `machines` list. Raw assets go in `users/NAME/`. Nothing in `src/` names a person.
- Per-machine differences are a `define-method` on that machine's class, usually `(append (next-method) ...)`. Never test the hostname.
- User generics (`user-packages`, `user-services`, `user-desktop`, `user-groups`, `user-environment`) dispatch on `(user, machine)`; see `src/dots/user.scm`.
- `src/dots/machine.scm`: `<machine>`, `<workstation>`, `<guest>`, the `machine-*` generics and `machine->operating-system`. A workstation collects its users' desktop PAM and `/etc` files and installs crash capture.
- `src/dots/core.scm`: the roles (`<compositor> <bar> <picker> <terminal> <editor> <notifier> <lock> <idle> <wallpaper> <toolkit> <agent>`), the `component-*` questions, and `define-component`.
- `src/dots/desktop.scm`: the `desktop` record (role lists with the primary first, plus `theme`, `themes`, `mcp-servers`, `skills`, `instructions`, `models`).
- `src/dots/home/services/`: one file per desktop program. `src/dots/agent/`: agents, MCP servers, usage readers, local models.
- `src/dots/hardening.scm` (sysctls, kernel arguments, module blacklist, `open` for firewall rules), `src/dots/crash.scm`, `src/dots/theme/`, `src/dots/packages/` (the dots channel).
- `skills/`: skills shipped to every user's agents. `mcp/`: the dots MCP server scripts. Both stay outside `src/`: guix loads everything under a `-L` directory as a module, so a script there would run during every build.

## Components

A component is one `define-component` form: `(define-component niri <compositor> (launch (c) "niri --session") (config-files (c desktop) ...))`.
- Each clause names a question without its `component-` prefix and takes the question's own arguments.
- A wrong count, an unknown question, or a question answered twice fails at expansion.
- `#:name` sets the component name when it differs from the variable (`claude-code` is `claude`). `#:slots` adds slots.
- A new question is a generic with a default in `core.scm` plus one entry in `%question-arity`. Core checks that table against the generics when it loads.
- New behaviour is a slot or a method, never a value hardcoded where it is used.

## Themes

- A desktop's `theme` is the default; `themes` lists the others built beside it.
- Every theme's files are in the generation under `~/.local/share/dots/themes/NAME`. The `~/.config` entries that differ between themes point through `~/.local/state/dots/theme`.
- `dots-theme NAME` repoints that link and runs the theme's `retint`: each primary's `component-retint`, which defaults to its reload command.
- The choice is state: a reconfigure keeps it unless that theme is no longer declared.

## Agents

- Agents are the `agents` role; the head is the default (`Mod+A` in niri). Every agent reads the desktop's `mcp-servers`, `skills`, `instructions` and `models`, and renders them in its own format.
- A new server is an `mcp-server` value, never hand-written JSON. A new agent is a `define-component` on `<agent>` that answers `config-files`/`home-files`/`etc-files`, plus `usage` (reading its own local logs) and `ask` (how to start it with a prompt).
- `dots-agents [DAYS]` prints sessions, tokens and limits per agent, and writes `$XDG_STATE_HOME/dots/agents.lisp`.
- A `model` record becomes a `model-NAME` shepherd service running llama-server (`herd start model-NAME`), and a provider entry for the agents that take one.
- Crashes: the kernel pipes every core to `/etc/dots/crash-handler`. It keeps the core under `/var/lib/dots/crashes/UID` and raises an Activity record. `dots-crash` lists the crashes; `dots-crash ID` hands one to the default agent with the `diagnose-crash` skill.
