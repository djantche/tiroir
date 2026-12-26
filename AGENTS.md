# Tiroir

Tiroir is a graphical, keyboard-first file manager for Omarchy: [yazi](https://github.com/sxyazi/yazi)'s keys, modes, tasks and configuration, in [Folio](https://github.com/omacom/folio)'s window and style. It is not a terminal app: it has its own Qt Quick window, and uses it to show what a terminal can't (real previews, task progress bars, which-key popups, a live status line) with a modern, slightly geeky look that follows the Omarchy theme.

The owner doesn't write Rust or C++ daily: explain choices in plain terms, keep the code readable, and prefer a small working step over a large rewrite.

## Where things come from

- **Folio is the base.** Tiroir started from `omacom/folio`'s code (C++17, Qt 6 Quick, CMake), without its history or a remote pointing at it: this repository's history begins with Tiroir. Every `Folio`/`folio`/`FOLIO` was renamed to `Tiroir`/`tiroir`/`TIROIR` (files, identifiers, app id, D-Bus names, portal, config and cache folders), so Tiroir installs and runs beside Folio. Taking a fix from Folio means reading it on GitHub and applying it by hand, with the same rename.
- **yazi is the specification.** `reference/yazi/` is a pruned copy of yazi's Rust sources, kept only to read. It is never built or linked; behavior is ported to C++, not translated line by line. `reference/README.md` says which crate holds what.
- **The roadmap** is `plans/tiroir.md`: what is done, what is next, and the decisions taken. Update it when a milestone lands or a decision changes.

## Decisions already taken

- Stack: C++ and Qt Quick, as every Omarchy app. No Rust in the build.
- Vim-first: in the file views every key means what it means in yazi, and yazi's keymap wins over any Folio shortcut it clashes with. A bare letter is a command, never type-to-filter (filtering is `f`, finding is `/`). Space toggles the selection and Tab shows the preview (yazi's `spot`). Folio shortcuts that don't clash stay.
- yazi's three columns (parent, current, preview, in `[mgr] ratio`) are the default view. Folio's columns, list and grid stay, a key away, with the sidebar, the mouse and drag and drop.
- Keys: `KeyMap` (keymap.{h,cpp}) reads yazi's keymap, `KeyEngine` (keyengine.{h,cpp}) takes the window's keys ahead of every Shortcut while the files have the keyboard, and `FolderPane.runCommand` runs each command. A new command is a case there, named as yazi names it. Only the arrows, Home, End and page keys are passed through to Folio's views; F6 moves the keyboard between sidebar, files and details. Ctrl+H and Ctrl+L go to the sidebar and back, as vim and tmux move between panes, and the sidebar takes j, k, gg, G, l, o and h; so a path is typed after Alt+D and hidden files are `.` only.
- Settings: `YaziConfig` (yaziconfig.{h,cpp}) reads yazi's `yazi.toml` preset with the user's over it, and exposes each setting once it's ported. A mistake in `keymap.toml` or `yazi.toml` is said in the pane's banner with its line.
- Tasks: file work keeps Folio's queue, one copy or move at a time, never yazi's parallel workers. `Tasks` (tasks.{h,cpp}) lists it for `TasksPanel.qml` (`w`); new background work goes through `FileOps` so it shows there. Succeeded tasks leave the list, failed ones stay until dismissed, and the banner never shows file work.
- Nothing dims the window behind a dialog or panel (the owner finds it ugly): a card stands out by its accent border.
- The preview window (Tab) opens floating, by itself rather than through a window rule. Dialog buttons are reached with the arrows and h j k l as well as Tab; confirmations take yazi's y and n.
- yazi's three columns are `FolderTrio.qml` (view `trio`); Folio's columns, list and grid are Ctrl+1–3, the trio Ctrl+4.
- No split view: Folio's two side-by-side panes were removed. yazi's tabs take their place; each tab is a pane with its own `Backend` and `FileOps`, made the way `Windows::makePane` makes the window's.
- Finding: `/` and `?` type in a line at the foot of the files, as vim's, and move the cursor without hiding anything; `S` is ripgrep's results as a folder, as `s` is fd's; `z` and `Z` pick in Tiroir's own window (`JumpPicker.qml`, `Jumper`), never fzf in a terminal. Tests keep zoxide in a folder of their own (`_ZO_DATA_DIR`).
- Running things: `;` and `:` show the command as sh will read it and run it only on Enter. Bulk rename and bulk create open `$EDITOR` in Omarchy's terminal (`xdg-terminal-exec`) and ask for a y or n on the list before doing it. Opening uses the user's own `[open]` rules, never the preset's, else the desktop's default app.
- Tabs: Ctrl+W closes one (Ctrl+C copies), the last one closing the window; `q` closes the window. One tab on each launch, none restored. The strip is under the path and shows from two tabs on.
- Proposals still to confirm with the owner are listed under *Open questions* in `plans/tiroir.md`; don't build on them before they move here.
- Configuration is yazi's format, read from Tiroir's own folder: `~/.config/tiroir/keymap.toml` and `yazi.toml` (same sections, keys, `prepend_keymap`/`append_keymap` and rules as yazi, so `cp ~/.config/yazi/*.toml ~/.config/tiroir/` works). yazi's preset files are the built-in defaults. Colors always come from the Omarchy theme, never from yazi's `theme.toml`. TOML is parsed with toml++ (`tomlplusplus`, header-only, in Arch's extra).
- Translations are written by hand and added with `scripts/i18n-sync.py` (see `docs/i18n.md`): no translation service, API key or scheduled workflow. A missing one shows in English and never fails CI.
- Kept from Folio: the 50 languages, the xdg-desktop-portal file chooser (`tiroir chooser`), drives and SFTP through GIO, and the plugin system with its four plugins (Dropbox, LocalSend, Tailscale, Transcode). Tailnet machines in the sidebar come from the Tailscale plugin.
- Code, comments, commit messages and docs are in English. The owner talks in French.

## Layout

```text
src/              the app: C++ backend (QObjects) and QML, flat, no CMake change for a new file
src/i18n/         en.json lists every string; one catalog per language
tests/            Qt Test suites, offscreen, registered in CMakeLists.txt
plugins/          bundled plugins (manifest.json, scripts, i18n)
share/            .desktop files, icon, portal and D-Bus service files
reference/yazi/   read-only yazi sources (see reference/README.md)
plans/tiroir.md   roadmap and decisions
docs/             i18n and plugin docs, README screenshots
```

## Porting a yazi behavior

1. Find the key and its command in `reference/yazi/yazi-config/preset/keymap-default.toml` (for example `{ on = "x", run = "yank --cut" }`).
2. Read the command's arguments in `yazi-parser/src/<layer>/<command>.rs` and what it does in `yazi-actor/src/<layer>/<command>.rs`, then the state it touches in `yazi-core/src/`.
3. Implement it in C++ in Tiroir's command dispatcher, reusing Folio's existing backend (`Backend`, `FolderModel`, `FileOps`, `Places`) rather than adding a second one. Folio already has a file operation queue with progress, conflicts and undo in `fileops.{h,cpp}`: yazi's task manager is built on it.
4. The command name and its arguments stay yazi's, so a user's `keymap.toml` works unchanged. An Omarchy-specific extra gets a name that yazi doesn't use.
5. Add a test that sends the keys to the real window (`tests/test_ui.cpp` shows how) and asserts the result.

## Building and testing

- `bin/build` compiles into `build/`, `bin/test` builds then runs every suite offscreen (`bin/test -V` for each test function, `bin/test -R test_ui` for one suite).
- Keep the build free of warnings. Before building, lint every QML file you changed: `/usr/lib/qt6/bin/qmllint --unqualified disable src/<File>.qml`.
- Look at the window after any QML change: `omarchy agent look app -- ./build/tiroir` prints a screenshot path. Use `--keys "j j l"` to press keys first, `--theme catppuccin-latte` for a light theme, `--language da` and `--language ar` for long words and right to left.
- Never start `./build/tiroir` directly from a shell: the window doesn't close and the command never returns.
- `cmake --install build --prefix ~/.local` puts Tiroir in the app launcher for the owner to try.

## Conventions (from Omarchy's app guidelines, which Folio follows)

- C++ owns state, files and processes as `QObject`s: a value QML shows is a `Q_PROPERTY` with `NOTIFY`, an action is a `Q_INVOKABLE`. QML owns layout and interaction.
- Follow the Omarchy theme and language live: colors from `theme.*`, corners from `theme.radius`, every visible string through `qsTr()`/`tr()` with `%1` placeholders and `%Ln` plurals, and listed in `src/i18n/en.json` (the catalog tests fail otherwise). Brand names and key names are not translated.
- React to events, never poll. Anything slow runs off the GUI thread or as an asynchronous `QProcess`; background work holds a `QEventLoopLocker` so it finishes after the last window closes.
- Careful with data: delete means trash unless the user asked for permanent deletion, never overwrite silently, save with `QSaveFile` and `setDirectWriteFallback(false)`.
- Say what's wrong in the window: a missing tool (`fd`, `rg`, `fzf`, `zoxide`), a failed command or a permission error is shown, never silently skipped.
- Comments explain why, in full sentences. Don't name a QML file after a Qt Quick type.

## Git

- Commit messages are short, imperative and in English ("Port yazi's visual mode").
- No mention of Claude or any AI in commits, pull requests or code: no `Co-Authored-By` trailer, no "Generated with" line.
- Commit or push only when the owner asks.
