# sys-clipboard.yazi

Synchronize files between the Yazi file manager and your system clipboard. Supports both copy and paste on Linux desktops (this copy dropped upstream's macOS and Windows support).

## Features

- **Copy**: Yank files in Yazi and make them available to other applications via the system clipboard.
- **Paste**: Copy files from the system clipboard into the current Yazi directory, with conflict resolution (overwrite / rename / skip).

## Requirements

| Platform | Copy | Paste |
| -------- | ---- | ----- |
| Linux (X11) | `xclip` | `xclip` |
| Linux (Wayland) | `wl-copy` (`wl-clipboard`) | `wl-paste` (`wl-clipboard`) |

## Installation

Vendored in this repo (a modified copy of XYenon/clipboard.yazi, renamed `sys-clipboard`), not installed with `ya pkg`: `ya pkg add XYenon/clipboard` would install upstream without the changes below. The keys are bound in `.config/yazi/keymap.toml`: `y` / `x` yank and copy to the system clipboard, `<C-p>` pastes.

## Behaviour in this copy

- Without a Wayland or X11 session (a TTY, SSH), copy and paste do nothing, silently.
- A successful paste shows a notification.
- Pasted files and folders are copied with `cp -a -H`: a yanked symlink is copied as what it points to, symlinks inside a folder stay links, permissions and times are kept. A copy that fails partway removes what it made (and an overwritten original is put back).
- A file or folder replaced by "overwrite" goes to the trash as `name.yazi-overwrite-bak` (`gio trash`) instead of being deleted; if trashing fails (no trash on that drive) it is kept next to the copy with a warning; the paste still counts as done.
- Every paste is recorded for `action-history.yazi`, so `u` undoes it; after an overwrite, `u` also puts the replaced file back from the trash.

## Troubleshooting

- **`Run command failed: …`** on copy or paste: install `wl-clipboard` (Wayland) or `xclip` (X11).
- **Copy or paste does nothing**: ensure Yazi runs in a Wayland or X11 session.
