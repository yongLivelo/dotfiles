# dotfiles

Managed with GNU Stow. Repo root mirrors `$HOME`.

## Stow

```bash
stow --no-folding .           # symlink everything into $HOME, file by file
stow --no-folding --delete .  # remove symlinks
```

`--no-folding` matters: without it, a fresh home with no `~/.local` gets that whole directory as one symlink into the repo, and program state (Neovim plugins, installers) then lands in git.

`.stow-local-ignore` excludes `.git`, `.gitignore`, `.githooks`, `AGENTS.md`, `README.md`, `others/`, `tests/`, `dotfiles_development_todo_list.md`, `development_dotfiles_todo_list.md`, and `custom_neovim_acp_plugin_architecture_execution_plan.md` — anything there is **not** symlinked into `$HOME` (e.g. `others/` holds backgrounds and misc files, never stowed).

## Config layout

| Path                                          | What                                                                                                                                                                                                                                                                                                                        |
| --------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `.config/fish/`                               | Fish shell (vi mode, `jk` to exit insert, oh-my-posh, zoxide, fzf, keychain)                                                                                                                                                                                                                                                |
| `.config/nvim/`                               | Neovim (LazyVim); Lua formatted with stylua (`stylua.toml`)                                                                                                                                                                                                                                                                 |
| `.config/kitty/`                              | Kitty terminal (JetBrains Mono, noctalia theme)                                                                                                                                                                                                                                                                             |
| `.config/niri/`                               | Niri WM (noctalia bar)                                                                                                                                                                                                                                                                                                      |
| `.config/noctalia/`                           | Noctalia desktop shell (Tokyo-Night theme)                                                                                                                                                                                                                                                                                  |
| `.config/yazi/`                               | Yazi file manager with custom plugins/flavors (`action-history.yazi`, `sys-clipboard.yazi`, `zoxide-add.yazi`); `keymap.toml` binds `u`/`U` to unified undo/redo and `a` to tracked creation                                                                                                                                |
| `.config/btop/`                               | Btop system monitor                                                                                                                                                                                                                                                                                                         |
| `.config/sesh/`                               | Sesh session manager config + window scripts                                                                                                                                                                                                                                                                                |
| `.config/opencode/`                           | OpenCode config (see below)                                                                                                                                                                                                                                                                                                 |
| `.claude/`                                    | Claude Code settings (`settings.json` with `workmux` hooks)                                                                                                                                                                                                                                                                 |
| `.gemini/antigravity-cli/`                    | Antigravity CLI (`agy`) settings (`editorMode: "vim"`, `vimInsertFirst: true`) and keybindings (`ctrl+e` -> `edit.open_editor`)                                                                                                                                                                                             |
| `.config/zathura/`                            | Zathura document viewer (Tokyo-Night theme)                                                                                                                                                                                                                                                                                 |
| `.peaclock/`                                  | Peaclock terminal clock/timer/stopwatch config (Tokyo-Night palette)                                                                                                                                                                                                                                                        |
| `.config/imv/`                                | imv image viewer (Tokyo-Night palette, vi binds)                                                                                                                                                                                                                                                                            |
| `.config/mpv/`                                | mpv media player (Wayland, hardware decoding, JetBrains Mono OSD)                                                                                                                                                                                                                                                           |
| `.config/environment.d/`                      | User session environment variables (`fzf.conf` sets Tokyo-Night `FZF_DEFAULT_OPTS` for portals/GUI-launched apps; `terminal.conf` sets `TERMINAL=kitty` explicitly so Noctalia uses kitty for `Terminal=true` apps instead of relying on auto-detection)                                                                    |
| `.config/xdg-desktop-portal/`                 | Portal backend preferences (`niri-portals.conf` routes `FileChooser` to `termfilechooser`)                                                                                                                                                                                                                                  |
| `.config/xdg-desktop-portal-termfilechooser/` | Terminal file chooser config (`config` deriving terminal from `$TERMINAL`, falling back to Kitty, for Yazi)                                                                                                                                                                                                                 |
| `.config/*-mimeapps.list`                     | Default applications (`niri-mimeapps.list`: imv for images, zathura for PDF, mpv for video; `kde-mimeapps.list`: Gwenview for images, Okular for PDF, Haruna for video)                                                                                                                                                     |
| `.local/bin/`                                 | Scripts: `godot-nvim` (Godot external editor), `to_resolve` (stream-copy video and convert AAC audio to PCM for Resolve Studio), `trash-undo` / `trash-redo` (restore or re-trash the last deleted batch), `sesh-term` (sesh picker; `--popup` draws it via `fzf-tmux`), `vscode-task-gen` (generates `.vscode/tasks.json`) |
| `.local/share/applications/`                  | Launchers (`com.blackmagicdesign.resolve.desktop`, `nvim.desktop`, `cava.desktop`, `peaclock.desktop`); the terminal ones run in Kitty                                                                                                                                                                                      |
| `.config/tmux/`                               | Tmux helper scripts for the workmux popup menu                                                                                                                                                                                                                                                                              |
| `.config/workmux/`                            | Workmux config (theme, agent defaults)                                                                                                                                                                                                                                                                                      |
| `.tmux.conf`                                  | Tmux (tpm plugins, workmux bindings/menu)                                                                                                                                                                                                                                                                                   |

## Notable non-defaults

- Tmux prefix is `C-a` (not `C-b`); press `C-a C-a` to open the sesh+fzf session picker
- In tmux, `prefix+w` opens the workmux menu (add/open/remove/close/dashboard/sidebar); `C-s` opens the workmux dashboard, `C-t` toggles the workmux sidebar, `C-a E` opens pane scrollback in Neovim, and `C-a A` opens an AI CLI popup in the current directory
- Outside tmux, Ctrl-A in fish also opens the sesh picker
- In fish vi modes, `Ctrl-Y` runs `y` (yazi, auto-cd on exit) and `Ctrl-Z` runs zoxide's interactive `cdi` picker; both repaint the oh-my-posh prompt afterwards
- Sesh sessions are defined in `.config/sesh/sesh.toml`; window layouts are fish scripts in `.config/sesh/scripts/*.fish`
- Godot socket pinning lives in a virtual lazy.nvim spec at `.config/nvim/lua/plugins/godot.lua` (no repo, runs at startup); `options.lua` only sets `vim.g.root_spec`
- `n` aliases `nvim`; `y` opens yazi and auto-cds on exit
- `ls` aliases `eza`
- `imv` aliases `imv-dir` (opens directory so arrow keys cycle images); `Ctrl-r` rotates 90° clockwise and `Ctrl-Shift-R` 90° counter-clockwise
- `cd` aliases `zoxide`
- `EDITOR` is `nvim`
- In Neovim, `Ctrl-C` in normal mode quits, `Ctrl-Alt-C` quits without saving (`<cmd>q<cr>`), and `Ctrl-Shift-C` in normal, insert or visual mode saves and quits (`<cmd>wqa<cr>`); Kitty unbinds its `kitty_mod+c` copy shortcut and tmux sets `extended-keys on` so the shift modifier survives
- In Neovim, `<leader>ay` in normal or visual mode yanks `@relative/path#Lstart-Lend` (or `#Lline`) to the system clipboard for AI prompts
- Restow with `stow --no-folding --restow .`; `git config core.hooksPath .githooks` enables the hooks (stylua, script syntax check, secret/state guard)
- In Neovim, `snacks.image` is enabled for inline image previews in markdown/buffers via Kitty graphics
- Noctalia applies Tokyo-Night themes to btop, kitty, niri, yazi, GTK, Qt, and more (wallpaper path in `.config/noctalia/noctalia-config.toml` points to `others/backgrounds/`)
- In yazi, `d` trashes (recoverable) and `D` deletes permanently; `u`/`U` run unified undo/redo (`action-history.yazi`, falling back to `trash-undo`/`trash-redo`) across create (`a`), rename, move, paste, and trash; `y`/`x` copy yanked files to the system clipboard and `<C-p>` pastes files or clipboard images (`sys-clipboard.yazi`, needs `wl-copy`/`wl-paste` or `xclip`/`pngpaste`)
- `fisher` and `nvm.fish` are vendored in `.config/fish/` (`fish_plugins` lists them) so a fresh stow gives a working shell offline; `fisher update` rewrites those tracked files — shortcut: the vendored copies go stale, delete them and let `fisher update` install on rebuild if that becomes a problem
- Resolve Studio on Linux still doesn't decode AAC audio, so `to_resolve` stream-copies video (`-c:v copy`) and converts only AAC audio tracks to PCM (in place for `.mov/.qt/.mkv`, otherwise to a same-base `.mov`; AAC audio-only to `.wav`, skipping files without AAC audio, with `-d` removing the original when a new file is written) before importing; keep backups because originals may be replaced on success

## OpenCode config

- `.config/opencode/opencode.jsonc` configures the default model and plugins (superpowers, ponytail) — no custom instructions, agents, or permission rules live here.
- `.config/opencode/.gitignore` intentionally keeps `node_modules/`, package manifests (`package.json`, lockfiles), `service.json`, and herdr's own files out of git; custom plugins added under `plugins/` are tracked, as are `opencode.jsonc`, `cli.json`, `commands/`, `skills/` and the `.gitignore` itself.
- `.config/opencode/skills/` holds local skills, one `<name>/SKILL.md` each (e.g. `socratic-tutor`), loaded on demand when their description matches the task.
- The theme is the built-in `tokyonight` from `cli.json`; `opencode` is not in Noctalia's `theme.templates.community_ids`, so no theme file is generated here.
- Neovim integrates with OpenCode via `nickjvandyke/opencode.nvim` (keymaps `<C-o>`, `<C-x>`, `go` and `goo`, defined in `.config/nvim/lua/plugins/myplugins.lua`).

## Tests

`tests/trash.sh` runs `trash-undo` / `trash-redo` against a throwaway trash (`XDG_DATA_HOME`/`XDG_STATE_HOME` under `$HOME/.cache`, since gio only trashes onto the home filesystem) and checks that an unwritable restore is reported instead of silently dropped. `tests/to_resolve.sh` generates a one-second clip and checks the conversion (including in-place `.mov`/`.mkv` re-encodes), the skip path, `-d`, and the failure exit code. `tests/godot-nvim.sh` checks the external editor against a headless nvim, including a path with a quote and a backslash, and that `:cd` moves the socket registration. `tests/vscode-task-gen.sh` checks the generated `tasks.json` (typed/blank cwd, empty command, overwrite decline) and that a failing writer leaves an existing file untouched. `tests/yazi-plugins.sh` runs the local yazi plugin self-checks (action-history swaps/chains/idempotent retries). `tests/pre-commit.sh` checks the pre-commit hook rejects bad staged fish/shell scripts in config dirs. `tests/lib.sh` holds the shared `check`/`present` helpers the shell tests source. None are stowed (`^tests` in `.stow-local-ignore`).

## Docs

`README.md` is the rebuild-from-scratch guide (package lists, install steps); this file is the map for working on the repo. Whenever a change adds, renames, or removes a config, script, or keybind, update **both** files in the same commit.
