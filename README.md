# Tiroir

![Tiroir showing a folder of photos in the grid](docs/grid.png)

Tiroir (`tiroir`) is a keyboard-first file manager with its own window: [yazi](https://github.com/sxyazi/yazi)'s keys, modes, tasks and configuration, in the window and style of [Folio](https://github.com/omacom/folio), Omarchy's file manager, which it is forked from. It follows your Omarchy theme and language, and never crawls your home folder in the background: folders are read when you open them, and thumbnails are made when a tile needs one, shared with every other app through `~/.cache/thumbnails`.

Tiroir has just been forked: for now it behaves as Folio does, and yazi's keys arrive one milestone at a time (see [plans/tiroir.md](plans/tiroir.md)).

- **Three views**: Finder-style columns, a list that opens folders in place as a tree, and a grid with real previews. Ctrl+1/2/3 switches.
- **Space previews** pictures, video, audio, PDFs, text and Markdown at full size, and the names inside archives, in their own window.
- **The sidebar** holds everything in your home folder, Tiroir-pinned folders, Recents, Trash with restore, your drives, and the machines on your tailnet, which open over SFTP.
- **Right-click** (or Alt+Enter) to open with another app, rename, duplicate, compress, share by Dropbox link, Taildrop or LocalSend, and delete. Copy and paste work with other apps, and nothing is ever overwritten.
- **Plugins** add sidebar sections, Share entries and views; Tailscale, Dropbox and LocalSend are plugins too. [docs/plugins.md](docs/plugins.md) shows how to write one.

| Columns | Preview |
| --- | --- |
| ![The column view, four folders deep](docs/columns.png) | ![A photo in the preview window](docs/preview.png) |

## Keys

| Key | Does |
| --- | --- |
| Arrows, ⏎ | Move, open |
| Space | Preview |
| Backspace, Alt+← / Alt+→ | Up, back, forward |
| Ctrl+L | Type a path |
| Type a name | Show only what matches here |
| / | Search here and below |
| Ctrl+C / X / V | Copy, cut, paste |
| F2, Delete | Rename, move to the trash |
| Ctrl+Shift+N | New folder |
| Ctrl+P | Pin the folder |
| Ctrl+N | New window |
| Tab, Shift+Tab | Sidebar, panes and details |
| ? | Every other shortcut |

## Open and save dialogs

Tiroir can also be the Open and Save dialog in other apps. `tiroir chooser` is a file chooser for xdg-desktop-portal, which apps like Firefox, Chromium and every Flatpak ask for their dialogs. To use it, put this in `~/.config/xdg-desktop-portal/hyprland-portals.conf`:

```ini
[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.FileChooser=tiroir
```

Then `systemctl --user restart xdg-desktop-portal`. A dialog is then a Tiroir window, with a bar along the bottom for the name to save under, Cancel and the button that answers. When the app offers a choice of filters (Images, All files), they're under the funnel beside the view buttons, or Ctrl+F. ⏎ on a file or a double click picks it, Ctrl+⏎ answers from anywhere, and Escape or closing the window cancels.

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
