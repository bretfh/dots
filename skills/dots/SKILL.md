---
name: dots
description: Use for questions and changes to a Dots Guix machine or Home, including shortcuts, themes, desktops, programs, accounts, agents and services. Trace choices to site.scm, scope the edit, and build with Guix.
---

# Dots

Start in the site directory named in this login's instructions. Read the relevant declarations in `site.scm` and any local conventions in the adjacent skill file `notes.md`. Use the Dots MCP server to trace the choice. For a question about current behavior, also check the installed Home or live session below. A question alone calls for no edit.

## Write the smallest site change

For a site edit, read the site, check the selected component with MCP, then edit and build. Use the example below as the pattern. Save framework source searches for a concrete build error or a request about implementation.

Selecting a program also installs its packages. The default `component-packages` method uses the implementation name. A component can therefore work without its own `packages` clause. Check the executable under `$home/profile/bin` after the build. There is no need to add the selected program again as an application.

A desktop chooses a program once for all its sessions. To change just one user's choices, inherit the shared desktop and give that user the derived value. To give them a new command, attach a component to that user. This complete site gives only `writer` Vim and a command that prints today's date.

```scheme
(use-modules (dots))

(define-desktop shared
  (inherit default-desktop)
  (session niri sway))

(define-desktop writing
  (inherit shared)
  (editor vim))

(define-component calendar <application>
  (packages (c) '("coreutils"))
  (commands (c home)
    (list (command #:name 'today #:scope 'home
                   #:description "Print today's date"
                   #:command "date +%F"))))

(define owner (user #:name "owner" #:desktop shared))
(define writer
  (user #:name "writer" #:desktop writing
        #:applications (list calendar)))

(site (machine #:host "demo" #:users (list owner writer)))
```

Declare each desktop field once. Put all sessions in one field, as in `(session niri sway)`. An inherited desktop already has those sessions. When a choice applies to all of them, set the role once next to `inherit` and leave `session` alone. If Guix reports "a field was declared twice", look for a repeated field in the same form.

Preserve the site's other declarations and the final `site` expression. Keep a new component in the site file unless the site already organizes it elsewhere.

- Select a role with `(terminal wezterm)`, `(picker wofi)` or `(bar waybar)`. An extra application installs alongside the selection. A built-in picker belongs to its session. Changing the application picker does not imply changing window selection, password prompts or every caller of the old program.
- For just one machine, look for its `user-desktop` method. Put the choice in its existing `(desktop (inherit base) ...)` where `base` comes from `(next-method)`. Preserve shared defaults for other machines.
- `(theme ef-dream)` chooses the default. `themes` lists the other theme objects. An existing selection survives a reconfiguration while it remains available. Run `dots-theme` without arguments to inspect it.
- Managed Niri and Sway display runnable commands in the Mod+P menu. Mod+D opens applications. A shortcut is optional. Add `(bindings (list (key-binding "Mod+G" 'today)))` to the desktop that has the command. Extend existing lists instead of replacing their contents.

## Answer from the right source

| What the user asks about | Where to look |
|---|---|
| Which declaration wins | MCP `machines`, then `explain` with a role or shortcut such as `picker`, `Mod+E` or `Mod4+E`. Use the returned file and line. |
| Which program implements it | `desktop` or `commands` for the target machine and user. Call `component` with a concrete name such as `fuzzel`. A native operation may have no shell command. |
| Which GOOPS method applies | `question` takes a generic such as `open-editor`. Search this skill's generated `reference.md` for its name. In a Guix REPL, `(method-chain open-editor vim alacritty)` returns the applicable methods. |
| What is installed | Run `dots-home explain NAME` or `dots-home commands` in that login. MCP reads the checkout by default, including uncommitted edits. |
| What is running | Check the target session's `XDG_CURRENT_DESKTOP` and compositor socket or process. Use `herd status SERVICE` for a Shepherd service. A default or installed session alone cannot identify a running one. If you cannot observe it, say so. |

## Check edits with Guix

1. Build the affected Home immediately after the edit. MCP `build` runs `guix home build`. Supply `machine` and `user` explicitly. A dry run produces no generation. Fix any reported file and line before proceeding.
2. Pass the returned `/gnu/store/…-home` path unchanged as `generation` to `snapshot` or `commands`. Omit `machine` and `user` when passing a generation. Use `diff` to compare with the invoking user's installed Home. For a different account, compare its own before and after outputs. If a shared declaration changed, check a login that should have stayed unchanged too.
3. Test the built Home directly, without activation. Set `home` to the store path returned by `build`. For each affected session, use the shell to check the menu and run any harmless new command as shown below. Use `run --dry-run NAME` for an action with side effects. A successful build alone cannot tell you if a program accepts its arguments. Repeat after the last edit.

For the example below, skip the first line if MCP already returned the Home path.

```sh
home=$(dots build home --host demo --user writer) || exit 1
reader="$home/files/.local/bin/dots-home"
"$reader" commands
for session in niri sway
do
  XDG_CURRENT_DESKTOP="$session" "$reader" menu
  XDG_CURRENT_DESKTOP="$session" "$reader" run today
done
```

Use the site's pinned Guix profile and the framework's `bin/dots` when working from a checkout. Build System changes such as accounts, kernel or system services with `dots build system --host HOST`. For a graphical or service test use `dots build vm --host HOST --user LOGIN --run`. Report the generation, the checks that ran and any uncertainty. Only the user applies changes. Commit only when asked and stage named paths.

## Other tasks

- **New site.** Preview with `dots init --site DIR --from ./dots --desktop --user LOGIN --host HOST --preview`. Relative inputs resolve under DIR. Omit `--preview` to create `DIR/site.scm`. Use `#:dots "dots"` for files, `#:desktop niri` for one session, or omit the desktop for a headless Home. The Emacs starter respects existing init files.
- **Machines.** A machine with no boot policy targets Home. Use `#:class <guest>` or a workstation class with its mounts for a System. `define-machine` also creates a class for specialization. See `src/dots/site/machine.scm` and `src/dots/site/user.scm` for the generics.
- **Session exceptions.** Only when a choice differs between sessions, wrap the affected session object inside the single session field. For example, `(session niri (with-components sway #:editor vim))` changes only Sway.
- **Components.** `define-component` creates the class, default object and methods. Each clause names a generic without its `component-` prefix. Use `packages` and `install-services` for installation, `services` for Home and `autostart` for session processes. For framework extensions, see `src/dots/component.scm` and the `session-component`, `session-start` and `open-editor` methods in `src/dots/desktop.scm`.
- **Modes.** Inspect with `dots-mode --status`. Modes coordinate effects such as idle inhibition and notifications. Device remaps are Shepherd services shared with direct requests. Inspect the owner before stopping a service. Test changes with `guix repl -L src tests/mode.scm` from the framework checkout.
- **Agents.** Add `#:agents (list claude-code) #:agent-tools (site-tools)` to a user. Select resources per client with `(agent qwen-code #:servers '() #:skills '() #:models '("small"))`. These settings configure clients and confer no isolation. Check assignments with `explain`, usage with `dots-agents`, and local model services with `herd status model-NAME`. Use `plan-command` to validate a proposed invocation without running it.
