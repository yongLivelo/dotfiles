# Development & Dotfiles TODO List

## 1. Yazi File Operations & Image Clipboard Plugin

> **Goal:** Create a unified file operation history plugin with global undo/redo support and external image paste functionality for Yazi.

- [ ] **Unified Action Stack (Undo/Redo)**
  - [ ] Implement event history tracking for file creation, deletion, renaming, and pasting.
  - [ ] Add working `undo` and `redo` actions linked to Yazi keybindings.
  - [ ] Ensure state persistence across file operations within the session.

- [ ] **External Clipboard Image Support**
  - [ ] Detect image data from system clipboard (`wl-clipboard` on Wayland/Niri, `xclip` fallback).
  - [ ] Automatically generate a default filename or prompt for the target filename upon paste.
  - [ ] Save the image directly to the active Yazi directory.

## 2. Lean AI Harness & Tmux + Neovim Integration

> **Goal:** Standardize skills, commands, and keybindings across `opencode`, `claude`, and `agy` via GNU Stow, while keeping Neovim's role minimal (fast `@file#Lstart-Lend` context yanking and `Ctrl+e` prompt drafting) and running interactive AI sessions inside Tmux + `sesh`.

- [ ] **Unified Harness Stow Package (`ai-harness/`)**
  - [ ] Create a single canonical directory in `~/dotfiles/ai-harness/` for shared **skills** (`ponytail`, `superpowers`, ADAPT review templates) and **slash commands**, symlinked via GNU Stow to `~/.config/opencode/`, `~/.claude/`, and `~/.config/agy/`.
  - [ ] Standardize input keybindings across `opencode`, `claude`, and `agy` (`Ctrl+e` to open/draft complex prompts in `nvim`, `Ctrl+p` / `Ctrl+n` history and menu navigation, and Vi editing mode).

- [ ] **Lightweight Neovim Context & Tmux Helpers**
  - [ ] Add a minimal LazyVim keymap (`<leader>ay` in Normal/Visual mode) to yank `@relative/path#Lstart-Lend` directly to the system clipboard for pasting into your AI Tmux pane.
  - [ ] Keep `opencode.nvim` configured for quick in-editor queries without building custom MCP/RPC bridges.
  - [ ] Add a `C-a E` binding in `.tmux.conf` to capture pane scrollback into a temporary Neovim buffer (`q` to close) for easy searching and copying of AI outputs.
  - [ ] Add an optional `sesh` Fish window layout or Tmux popup binding (`C-a a`) launching `<active_harness> -c` in the current project root.

## 3. Comprehensive Ponytail Audit

> **Prerequisite:** Defer execution until access to a high-capacity frontier model (e.g., Claude Opus / Hydrogen) is available.

- [ ] Obtain required frontier model API access.
- [ ] Configure local audit scripts to feed codebase context to the model.
- [ ] Execute comprehensive `ponytail` audit and record findings/remediations.

## 4. Dotfiles Polish & Zero-Error Verification

> **Goal:** Audit, standardize, and test the entire dotfiles repository across Niri, KDE Plasma, Neovim, Tmux, Fish, and terminal utilities so every symlink, keybind, theme, and script works cleanly and portably with zero errors.

- [ ] **Symlink, Additional Configs, Packages & Documentation Hygiene**
  - [ ] Verify all GNU Stow packages deploy cleanly with zero conflicts or broken symlinks.
  - [ ] Validate additional configs (`peaclock`, `satty`) and additional downloads tracked in `README.md`.
  - [ ] Export declarative native (`pacman -Qqe`) and AUR (`pacman -Qqm`) package lists into `~/dotfiles/packages/` and pair them with an idempotent `bootstrap.sh` install/restow script.
  - [ ] Ensure `AGENTS.md` and `README.md` accurately reflect current directory structure, prefixes, and package dependencies.

- [ ] **Username & Path Portability**
  - [ ] Audit the entire repository (`grep -rn "/home/julio"`) and replace any hardcoded home paths in configs, `.desktop` files, `obsidian.nvim` settings, and scripts with `$HOME`, `~`, or XDG variables (`$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`).

- [ ] **Shell, Multiplexer & Editor Health**
  - [ ] Run `:checkhealth` in Neovim (LazyVim) and resolve all warnings, missing providers, or broken lazy plugin specs.
  - [ ] Verify Fish shell startup time, `keychain` SSH/GPG agent loading, `sesh` + `fzf` session switching (`C-a C-a`), and Vi keybindings.
  - [ ] Confirm consistent Tokyo Night theming and Nerd Font rendering across Kitty, Noctalia, Tmux, LazyVim, Yazi, Zathura, `imv`, `mpv`, `peaclock`, `satty`, Oh My Posh, and Vimium C.

- [ ] **Keybind Conflict, Git Hook & Script Validation (`dotfiles/.local/bin/*`)**
  - [ ] Audit global and app-level keybindings (Niri, Tmux `C-a`, Neovim, Fish, Yazi) for collisions or dead mappings.
  - [ ] Add a `.git/hooks/pre-commit` check (and setup helper) that runs `shellcheck` on `.local/bin/*`, validates Lua formatting (`stylua --check`), and blocks accidental commits of local tokens or machine-specific state files.
  - [ ] Audit all scripts in `dotfiles/.local/bin/*`: remove redundant or unused scripts, fix bugs/hardcoded paths, and verify executable permissions and clean `shellcheck` output.
  - [ ] Refactor `dotfiles/.local/bin/to_resolve` so it stream-copies video (`-c:v copy`) and converts only AAC audio tracks into DaVinci Resolve-compatible uncompressed PCM (`-c:a pcm_s16le` / `pcm_s24le` in a `.mov` container, skipping files without AAC audio), while preserving the `-d` flag to replace/delete the original file and live `ffmpeg` progress output.
