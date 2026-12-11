# Tiroir

![Tiroir showing a folder of photos in the grid](docs/grid.png)

Tiroir (`tiroir`) is a keyboard-first file manager with its own window: [yazi](https://github.com/sxyazi/yazi)'s keys, modes, tasks and configuration, in the window and style of [Folio](https://github.com/omacom/folio), Omarchy's file manager, which it is forked from. It follows your Omarchy theme and language, and never crawls your home folder in the background: folders are read when you open them, and thumbnails are made when a tile needs one, shared with every other app through `~/.cache/thumbnails`.

Tiroir has just been forked: for now it behaves as Folio does, and yazi's keys arrive one milestone at a time (see [plans/tiroir.md](plans/tiroir.md)).

- **Three views**: Finder-style columns, a list that opens folders in place as a tree, and a grid with real previews. Ctrl+1/2/3 switches.
- **Tab previews** pictures, video, audio, PDFs, text and Markdown at full size, and the names inside archives, in their own window.
- **The sidebar** holds everything in your home folder, Tiroir-pinned folders, Recents, Trash with restore, your drives, and the machines on your tailnet, which open over SFTP.
- **Right-click** (or Alt+Enter) to open with another app, rename, duplicate, compress, share by Dropbox link, Taildrop or LocalSend, and delete. Copy and paste work with other apps, and nothing is ever overwritten.
- **Plugins** add sidebar sections, Share entries and views; Tailscale, Dropbox and LocalSend are plugins too. [docs/plugins.md](docs/plugins.md) shows how to write one.

| Columns | Preview |
| --- | --- |
| ![The column view, four folders deep](docs/columns.png) | ![A photo in the preview window](docs/preview.png) |

## Keys

Tiroir is vim-first: over the files every key means what it means in [yazi](https://yazi-rs.github.io/docs/quick-start), and yazi's keymap wins over any other shortcut. Ctrl+C, Ctrl+X and Ctrl+V copy, cut and paste files, as in any file manager. `~` or F1 lists them all, from the keymap as it is.

| Key | Does |
| --- | --- |
| j / k, gg / G, Ctrl+U / Ctrl+D | Move, top and bottom, half a page |
| h / l, H / L | Parent folder / into a folder, back / forward. In the list, h / l close and open a folder in place; in the grid, h j k l move in four directions. o or ⏎ goes into a folder in every view, Backspace goes up |
| g then h, c, d | Home, ~/.config, ~/Downloads (a popup shows what can follow) |
| ⏎ or o, O | Open, open with |
| Tab | Preview, in a floating window: h / l previous and next file, j / k scroll, o opens, p plays or pauses, Tab, q or Esc closes |
| Space, Ctrl+A, Ctrl+R, Esc | Mark, select all, invert, let go |
| v / V | Visual mode: select / unselect from here as you move |
| y / x / p, Ctrl+C / X / V | Copy, cut, paste (copied items get a green mark, cut ones a red one) |
| P, Y | Paste over what's there (it goes to the trash), forget what's copied |
| - / _ | Link here to what's copied, absolutely / relatively |
| a | New file, or folder when the name ends with / |
| c then c, d, f, n | Copy the path, folder, name or name without extension as text |
| d / D | Move to the trash / delete permanently (it asks: y or n, h / l between the buttons) |
| r | Rename |
| . | Hidden files |
| , then a letter | Sort: m/M modified, s/S size, a/A or n/N name, e/E extension (capital: the other way round) |
| m then a letter | Shown after each name: s size, m modified, b created, p permissions, o owner, n nothing |
| g f | Follow the link under the cursor |
| w | Task manager: j / k choose, x cancels, ⏎ shows in full, w or Esc closes |
| f / s / S | Filter this folder / search names here and below / search inside the files below, with ripgrep (Ctrl+S ends it) |
| / / ?, n / N | Find a name here as you type, down or up, then the next or previous one (a capital minds case) |
| z / Z | Jump to a file or folder below (fd) / to a folder you've been to (zoxide), picked as you type |
| g t | The trash |
| t t, 1 to 9, [ / ] | A new tab on this folder; go to a tab by its number, or the previous / next one |
| { / }, t r, Ctrl+W | Move the tab, name it, close it (the last one closes the window) |
| ; / : | Run a shell command (: in a terminal) on the selected files, written as `%s`, `%h`, `%d`, after showing what it will run; its failure stays in the task manager |
| o, ⏎ / O | Open the selected files with their default app, or with your own `[open]` rules from `yazi.toml` / choose the app |
| r with 2 or more selected, A | Edit all the names (or write new ones, a trailing `/` for a folder) in $EDITOR in your terminal, then confirm the list; one undo |
| q | Close the window |
| Arrows, Home, End, Page keys | Move, as in Folio (the grid moves in two directions) |
| Ctrl+H / Ctrl+L | To the sidebar / back to the files (in the sidebar: j / k, gg / G, l, o or ⏎ opens, h or Esc goes back) |
| Alt+D | Type a path |
| Ctrl+1 / 2 / 3, Ctrl+4 | Folio's columns, list or grid; yazi's three columns |
| Ctrl+Shift+N, Ctrl+P, Ctrl+N | New folder, pin the folder, new window |
| F6, Shift+F6 | Sidebar, files and details |

## Tasks

Copies and moves run one at a time, in the order asked for; the status line shows that something is under way. `w` lists what runs, what waits and what failed, with its progress, speed and time left. A task that succeeds leaves the list; one that failed stays, with its errors, until `x` lets go of it. A long one that ends while Tiroir is out of sight is said in a notification.

What yazi does that Tiroir doesn't yet says so in the window when its key is pressed.

Tiroir opens in yazi's three columns: the folder above, the folder you're in, and a look at what's under the cursor. A status line under them says the mode, the item, what's selected or on the clipboard, its permissions and where you are in the folder.

### Your own keys

`~/.config/tiroir/keymap.toml` is read over yazi's keymap the way yazi reads `~/.config/yazi/keymap.toml` (`keymap`, `prepend_keymap`, `append_keymap`), and followed as it's saved, so `cp ~/.config/yazi/keymap.toml ~/.config/tiroir/` works. A mistake in it is shown with its line, and yazi's own keymap stays in place.

### Your own settings

`~/.config/tiroir/yazi.toml` is read over yazi's defaults the same way, live. Tiroir follows `[mgr] ratio`, `linemode` and `scrolloff` so far; the rest is read and left for later. Colors always come from the Omarchy theme.

## Open and save dialogs

Tiroir can also be the Open and Save dialog in other apps. `tiroir chooser` is a file chooser for xdg-desktop-portal, which apps like Firefox, Chromium and every Flatpak ask for their dialogs. To use it, put this in `~/.config/xdg-desktop-portal/hyprland-portals.conf`:

```ini
[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.FileChooser=tiroir
```

Then `systemctl --user restart xdg-desktop-portal`. A dialog is then a Tiroir window, with a bar along the bottom for the name to save under, Cancel and the button that answers. When the app offers a choice of filters (Images, All files), they're under the funnel beside the view buttons, or Ctrl+Shift+F. ⏎ on a file or a double click picks it, Ctrl+⏎ answers from anywhere, and Escape or closing the window cancels.

Its windows have their own app id, `tiroir-chooser`, and open at 875×600, the size Omarchy gives its floating windows. To float and center them the way Omarchy does GTK's dialogs, add this to `~/.config/hypr/hyprland.lua`:

```lua
o.window("tiroir-chooser", { tag = "+floating-window" })
```

| Open | Save |
| --- | --- |
| ![Open, in Pictures with the app's Images filter](docs/chooser-open.png) | ![Save, with the name selected up to its extension](docs/chooser-save.png) |

Two things it leaves out. Some apps add their own choices to a dialog (an encoding, say); those aren't shown, and the app keeps its defaults. And the dialog isn't attached to the app's window: it opens as a window of its own, not over the app.


Tiroir is C++ and Qt Quick. `bin/build` compiles it into `build/tiroir`, and `bin/test` runs the tests. `cmake --install build --prefix ~/.local` puts it in the app launcher. `reference/yazi/` holds yazi's sources as the specification for its behavior; nothing there is built.

## License

Tiroir is released under the [MIT License](LICENSE), as Folio and yazi are.
