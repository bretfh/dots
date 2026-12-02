---
name: diagnose-crash
description: Diagnose a crash that dots captured - a core dump under /var/lib/dots/crashes/UID with a record of the program, signal and the binary's store path. Use when handed a crash by dots-crash, or asked why a program on a dots machine crashed.
---

# Diagnose a crash

The kernel hands every core dump to `/etc/dots/crash-handler`. It keeps the core, plus a record `ID.scm` beside it: pid, uid, signal, time, comm, the binary's resolved path, and the core's path. Only the ten newest cores per user are kept.

## Establish the facts

1. Read the record. `exe` is the exact binary. Under `/gnu/store` its directory names the package, version and exact build; check whether the active profile still carries that build (`readlink -f $(which NAME)`), since a crash in an old generation may already be fixed.
2. Get a backtrace without running anything: `guix shell gdb -- gdb -batch -ex 'bt full' -ex 'thread apply all bt' EXE CORE`.
3. Symbols: if the frames are `??`, look at `guix show PACKAGE` for a `debug` output. If there is one, `guix build PACKAGE` prints each output's path; point gdb at the debug one with `-ex 'set debug-file-directory DEBUG-PATH/lib/debug'`. If there is none, say so plainly and don't guess from addresses.
4. Signal: 11 is SIGSEGV, 6 is SIGABRT (read the abort message in the backtrace), 4 is SIGILL, 7 is SIGBUS, 8 is SIGFPE.

## Decide

- If the frames are in a dots-declared program or config (a component, an `mcp-server`, a package under `src/dots/packages`), find the line and say what to change. Don't apply it: the user applies changes.
- If it is upstream, check whether a newer guix version exists (`guix show PACKAGE`), and whether the backtrace matches a known issue. Then draft a report (version, store path, signal, top frames, how to reproduce) for the user to send. Never send it yourself.
- If the core is truncated (2 GiB cap) or the binary was garbage collected, say so and stop.
