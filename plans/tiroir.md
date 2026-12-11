# Tiroir: roadmap

yazi's way of moving through files, in Folio's window. Each milestone ends with `bin/test` green, the window checked with `omarchy agent look app`, and its keys listed in the `?` overlay and the README.

Folio's own roadmap is in its repository, `plans/folio.md` on github.com/omacom/folio.

## 0. Setup (done)

- Started from Folio's code (not its history), renamed to Tiroir everywhere, running beside Folio.
- Pruned yazi sources in `reference/yazi/` as the specification.
- `AGENTS.md`, this roadmap, CI reading Folio's package recipe for dependencies.
- Folio's split view removed.

## 1. Key engine (done)

`KeyMap` (preset + `~/.config/tiroir/keymap.toml`, live, errors shown), `KeyEngine` (chords, which-key popup, ahead of every Shortcut; arrows, Home, End and page keys left to Folio's views), the help built from the keymap, `look --keys`, and these commands mapped onto Folio: arrow, leave, enter, back, forward, cd, hidden, open, spot (Tab), escape, toggle (Space marks), toggle_all, yank, paste, remove, rename, filter (f), plugin fd (s), help (~, F1), quit/close. Others say they aren't there yet. F6 moves the keyboard between sidebar, files and details; a file chooser's filters are Ctrl+Shift+F. 

What was planned:

- A `KeyMap` in C++ that reads yazi's `keymap.toml`: layers (`mgr`, `tasks`, `spot`, `pick`, `input`, `confirm`, `cmp`, `help`), `keymap`, `prepend_keymap`, `append_keymap`, `on` as one key or a sequence, `run` as one command or a list, `desc`. yazi's preset is the built-in default; `~/.config/tiroir/keymap.toml` is read over it and followed live.
- yazi's key notation (`<C-a>`, `<S-Enter>`, `<Esc>`, `<Space>`) mapped to Qt key events.
- A dispatcher that turns `run` strings into calls (`arrow 50%`, `sort mtime --reverse=yes`), with yazi's argument parsing.
- Which-key: after the first key of a sequence (`g`, `c`, `m`, `,`), a popup lists what can follow, as yazi's `which` does.
- The `?`/`~`/`F1` help overlay built from the keymap, filterable.
- Keys go to the engine only when no text field has focus.
- `main.cpp` learns the template's `OMARCHY_LOOK_KEYS` handling, so `omarchy agent look app --keys "g g j l"` can show the window after a key sequence (Folio's doesn't have it).

## 2. Moving around (done)

- yazi's three columns (`FolderTrio.qml`, view `trio`) are the default view: parent, current and preview in `[mgr] ratio`, with Folio's columns, list and grid on Ctrl+1–3 and the view button (Ctrl+4 comes back).
- `YaziConfig` reads yazi's preset `yazi.toml` with `~/.config/tiroir/yazi.toml` over it, live, errors shown with their line. Ported so far: `ratio`, `linemode`, `scrolloff`.
- `sort` (`,` and a letter) on Folio's per-folder orders, which gained reverse orders and yazi's extension order: alphabetical and natural are both the language's natural order; `btime`, `random`, `--sensitive` and `--translit` aren't there yet.
- `linemode` (`m` and a letter): size, mtime, btime, permissions, owner, none, per pane.
- A status line: mode (NOR, SEL while marking), size and name of the item under the cursor, selected, cut or copied counts, permissions, position.
- `follow` (g f), `reveal`, `scrolloff` on keyboard moves; arrow, leave, enter, back, forward, cd and hidden came with milestone 1.
- Left for later: yazi.toml's `sort_*` and `show_hidden` as defaults (Folio's stored ones still win), `show_symlink`.

## 3. Selecting and yanking (done)

- The selection works as yazi's on top of Folio's: with nothing marked, the item under the cursor is what commands act on (Folio selects it, which reads the same); Space marks, and once something is marked moving leaves the marks alone. `toggle_all` (C-a, C-r), `visual_mode` (v selects, V unselects, from where it started to the cursor), and `escape` in yazi's order: visual mode, then a filter or search, then the selection. The status line shows NOR, SEL or UNS.
- `yank` (y), `yank --cut` (x) and Ctrl+C/X/V go through the system clipboard, as Folio's copy and paste do, so yanked files paste in other apps too; yanking lets go of the selection. Copied items get a green marker, cut ones a red one. `unyank` (Y, X), `paste` (p), `paste --force` (P: what's there goes to the trash, undoably), `link` (-), `link --relative` (_), `hardlink` (C--).
- `remove` (d, D), `create` (a; a trailing `/` makes a folder, undoable), `rename` (r, `--cursor` honoured), `copy` (c then c, d, f, n: path, folder, name, name without extension, as text; this takes the clipboard's place, as there's only one).

## 4. Tasks (done)

- yazi's task manager (`w`, `TasksPanel.qml`), a panel over the files, run by the keymap's `[tasks]` layer: `j`/`k`, `x` cancel, Enter for the files, destination and errors, `w` or Escape to close, `~` help.
- `Tasks` (tasks.{h,cpp}) lists every pane's `FileOps` work: copies and moves with speed, time left and items left, trash, delete, compress, extract, undo, drive work, and links that failed. Shell commands join with milestone 7.
- Folio's one-at-a-time queue is kept rather than yazi's parallel workers: it's safer and as fast on one disk. Trash and delete still run beside a copy.
- Succeeded and cancelled tasks leave the list; failed ones stay until `x`.
- The banner keeps only problems, notices and slow connections: file work is a small bar and count in the status line, and Escape no longer cancels it.
- A desktop notification when work of 10 s or more ends with Tiroir out of sight.

## 5. Tabs

- `tab_create` (t t), `tab_switch` (1–9, `[`, `]`), `tab_swap` (`{`, `}`), `tab_rename` (t r), `close` (C-c), each tab with its own path, history, selection and view.
- A tab bar that stays out of the way with a single tab.

## 6. Finding (done)

- `find` / `find --previous` (/, ?) in a line at the foot of the files, in the status line's place, as vim's: the cursor goes to the next name that holds what's typed, as it's typed, and the part that matched is marked in the rows; Enter keeps it for `find_arrow` (n, N), which go round the ends; Escape puts the cursor back. Smart case. Nothing is hidden: that's `filter` (f).
- `plugin rg` (S) looks inside the files below with ripgrep: the results folder fills as they arrive, as `plugin fd` (s, Folio's own search) does, and each file shows the line it found. `escape --search` (C-s) ends either.
- `plugin fzf` (z) and `plugin zoxide` (Z) in Tiroir's own picker (`JumpPicker.qml`, `Jumper`), filtered as it's typed rather than by fzf in a terminal: z among everything fd lists under the folder, Z among the folders zoxide remembers. Every folder Tiroir goes to is told to zoxide, as yazi's zoxide plugin does.
- `plugin trash` (g t). The other `g` sequences come from the keymap (`cd ~`, `cd ~/.config`, …, `g Space` to type a path).
- A missing `rg`, `fd` or `zoxide` is said in the window with the package to install.

## 7. Shell, opening, bulk rename

- `shell` (`;`, `:` blocking) with yazi's `%s`, `%h`, `%d` substitutions, its output in a task.
- `open` (o, Enter) and `open --interactive` (O, S-Enter) through yazi's `[opener]` and `[open]` rules, falling back to the desktop's default app.
- `bulk_rename` with selected files: the list opens in `$EDITOR` in Omarchy's terminal, and the result is applied as one undoable task. `bulk_create` (A) the same way.

## 8. Configuration

- `~/.config/tiroir/yazi.toml`: `[mgr]`, `[preview]`, `[opener]`, `[open]`, `[tasks]`, `[which]`, followed live, with errors shown in the window and the defaults kept.
- `tiroir config check --json` for agents, following Folio's CLI pattern.

## 9. Look

- The geeky side: a monospace status line and which-key, task bars, a dense but quiet layout, still taking every color from the Omarchy theme and every corner from Hyprland's rounding.
- Checked on light and dark themes, in Danish and in Arabic.

## Decided

- Vim-first: yazi's keys win in the file views, bare letters are commands, narrowing moves to `f`.
- yazi's three columns are the default view; Folio's columns, list and grid stay.
- Space toggles the selection; Tab shows the preview (`spot`). Folio's Tab, which moves the keyboard between sidebar, pane and details, moves to another key in milestone 1.
- Folio's split view is removed (done); tabs replace it.

## Open questions

- **Sort per folder or per tab.** yazi sorts every folder of a tab the same way, from yazi.toml; Folio remembers an order per folder (inherited by the folders inside). Tiroir keeps Folio's for now, `,` choosing the shown folder's order. Should yazi.toml's `sort_by` be the default for folders without their own, or should Tiroir drop the per-folder memory?

- **Shipping.** A GitHub repository for Tiroir, and a package (AUR or omarchy-pkgs) once it's usable?
