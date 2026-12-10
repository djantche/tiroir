# Reference sources

Read-only code that Tiroir ports behavior from. Nothing here is built, linked or packaged, and nothing here is edited except to refresh it from upstream.

## yazi

[yazi](https://github.com/sxyazi/yazi), the terminal file manager whose keys, modes, tasks and configuration Tiroir takes on. MIT, see `yazi/LICENSE`.

- Upstream commit: `e035fec` (2026-12-10).
- Kept: the crates that hold behavior Tiroir ports, `Cargo.toml` for the workspace layout, `README.md`, `LICENSE`.
- Removed: everything tied to the terminal or to yazi's own runtime and distribution, which a Qt app replaces outright: `yazi-adapter` (terminal images), `yazi-term`, `yazi-tty`, `yazi-tui`, `yazi-emulator`, `yazi-ffi`, `yazi-binding` and `yazi-runner` (the Lua runtime), `yazi-dds` (cross-instance messaging), `yazi-vfs` and `yazi-sftp` (Tiroir uses GIO), `yazi-cli` (`ya`), `yazi-boot`, `yazi-build`, `yazi-codegen`, `yazi-headless`, `yazi-macro`, `yazi-packing`, `yazi-shim`, `yazi-version`, and nix, snap, assets, scripts and tooling files.

### Where to look

| To port | Read |
| --- | --- |
| A key and the command it runs | `yazi-config/preset/keymap-default.toml` |
| Defaults (layout ratio, sort, linemode, openers, open rules, previewers) | `yazi-config/preset/yazi-default.toml` |
| How a config file is read and merged (`prepend_keymap`, `append_keymap`, rules) | `yazi-config/src/` |
| A command's arguments (`arrow 50%`, `sort mtime --reverse`) | `yazi-parser/src/<layer>/<command>.rs` |
| What a command does | `yazi-actor/src/<layer>/<command>.rs` (layers: `mgr`, `tasks`, `input`, `pick`, `confirm`, `help`, `spot`, `which`, `cmp`, `app`) |
| State: tabs, folders, cursor, selection, yank, find, filter, history | `yazi-core/src/` |
| Background tasks: copy, cut, link, delete, trash, progress, cancel | `yazi-scheduler/src/` |
| Sorting, filtering, file metadata, copy/move primitives | `yazi-fs/src/` |
| fd, rg, fzf, zoxide, trash, previewers, the status line | `yazi-plugin/preset/plugins/*.lua`, `yazi-plugin/preset/components/*.lua` |
| Which-key popup, key dispatch | `yazi-fm/src/` (`router.rs`, `executor.rs`, `which/`) |
| The input line's vi editing | `yazi-widgets/src/input/` |
| File watching | `yazi-watcher/src/` |

### Refreshing

```sh
git clone --depth 1 https://github.com/sxyazi/yazi.git /tmp/yazi
# copy the kept crates and files over reference/yazi/, then update the commit above
```

Review what changed in the kept crates (`git diff --stat reference/`) and note behavior Tiroir should follow in `plans/tiroir.md`.
