## 1. Yazi File Operations & Image Clipboard Plugin

> **Goal:** Create a unified file operation history plugin with global undo/redo support and external image paste functionality for Yazi.

- [x] **Unified Action Stack (Undo/Redo)**
  - [x] Implement event history tracking for file creation, deletion, renaming, and pasting.
  - [x] Add working `undo` and `redo` actions linked to Yazi keybindings.
  - [x] Ensure state persistence across file operations within the session.

- [x] **External Clipboard Image Support**
  - [x] Detect image data from system clipboard (`wl-clipboard` on Wayland/Niri, `xclip` fallback).
  - [x] Automatically generate a default filename or prompt for the target filename upon paste.
  - [x] Save the image directly to the active Yazi directory.

## 2. Unified AI Harness Stow Package (`ai-harness/`)

> **Goal:** Standardize skills, slash commands, keybindings, and desktop notifications across `opencode`, `claude`, and `agy` via GNU Stow so both the standalone CLIs and the custom Neovim ACP plugin share one canonical prompt/command library.

- [ ] **Canonical Skills, Slash Commands & Notifications**
  - [ ] Create `~/dotfiles/ai-harness/` for shared **skills** (`ponytail`, `superpowers`, ADAPT review templates) and **slash commands**, symlinked via GNU Stow to `~/.config/opencode/`, `~/.claude/`, and `~/.config/agy/`.
  - [ ] Verify slash-command markdown files expose clean descriptions/arguments so the Neovim ACP plugin can auto-complete them on `/`.
  - [ ] Standardize fallback TUI keybindings across `opencode`, `claude`, and `agy` (`Ctrl+p` / `Ctrl+n` history and menu navigation, Vi editing mode) for standalone terminal sessions.
  - [ ] Configure desktop completion notifications (`notify-send` / terminal passthrough) across all three harnesses so you get alerted when a turn finishes or awaits approval (verify `libnotify` / `notify-send` works under Niri/Noctalia):
    - [ ] **OpenCode (`~/.config/opencode/`):** Add a lightweight plugin (`plugins/notify.js` listening for `session.execution.succeeded` / `session.idle` and `permission.asked`, or `opencode-notification` in `opencode.json`) that triggers `notify-send`.
    - [ ] **Claude Code (`~/.claude/settings.json`):** Add `Stop` and `Notification` command hooks running `notify-send` (and ensure `set -g allow-passthrough on` is set in `.tmux.conf` so Kitty OSC alerts pass through Tmux).
    - [ ] **Antigravity CLI (`~/.gemini/antigravity-cli/settings.json`):** Enable `"notifications": true` (or configure a `Stop` hook in `~/.gemini/config/hooks.json` calling `notify-send`).

- [x] **Legacy Tmux & Context Helpers (Superseded upon Section 3 completion)**
  - [x] Added `<leader>ay` in LazyVim to yank `@relative/path#Lstart-Lend` to the system clipboard.
  - [x] Configured `opencode.nvim` as an interim bridge (to be replaced in Section 3).
  - [x] Added `C-a E` (pane capture) and `C-a a` (tmux AI popup) in `.tmux.conf` (to be retired once Section 3 passes verification).

## 3. Custom Neovim ACP Plugin (`opencode` / `claude` / `agy`)

> **Goal:** Replace `opencode.nvim` and the two-pane Tmux AI split with a single, lightweight, self-contained Neovim Lua plugin speaking the Agent Client Protocol (ACP) over stdio JSON-RPC—providing a real Markdown chat buffer with full Vim scrollback, docked-by-default or floating persistent prompt drafting, cross-TUI session management, and seamless switching between `opencode`, `claude`, and `agy`.
>
> **Detailed Blueprint:** See `custom_neovim_acp_plugin_architecture_execution_plan.md`.

- [ ] **Multi-Agent Verification Gate (Prior Work & Git Diff Audit)**
  - [ ] Double-check the previous agent's implementations in Section 1 (Yazi plugin) and Section 4 (Stow symlinks, `stylua` formatting, `.git/hooks/pre-commit`, and `:checkhealth`) before writing new plugin modules.
  - [ ] Double-check `gitsigns.nvim` and `lazygit` configurations in Neovim (hunk navigation, diff previews, `autoread` / `:checktime` refresh behavior) to ensure AI file edits surface cleanly without regressions.

- [ ] **Core ACP Stdio Transport & Harness Registry (`lua/acp_agent/acp.lua`)**
  - [ ] Implement stdio JSON-RPC 2.0 client over `vim.system` supporting `opencode acp`, `agy acp`, and `claude-agent-acp` (with clean process lifecycle and `VimLeavePre` teardown).
  - [ ] Support `initialize`, `session/new`, `session/list`, `session/load`, `session/prompt`, `session/cancel`, and `session/request_permission`.
  - [ ] Add active harness switcher (`<leader>ah`) and fresh-session shortcut (`<leader>an`) across `opencode`, `claude`, and `agy` while preserving any unsent prompt draft.

- [ ] **Cross-TUI & Neovim Session Management (`<leader>as`)**
  - [ ] Implement session picker (`<leader>as` via `vim.ui.select`) querying ACP `session/list` (with local session-store fallback) filtered to the current project (`cwd`) so sessions started in standalone `opencode`, `claude`, or `agy` TUIs can be resumed inside Neovim—and vice versa.
  - [ ] Replay historical `user_message_chunk`, `agent_message_chunk`, and `tool_call` blocks into `chat.lua` on `session/load`, while starting a fresh session (`session/new`) by default on startup or harness switch.

- [ ] **Live Markdown Chat Buffer & Interactive Popups (`lua/acp_agent/chat.lua` + `ui.lua`)**
  - [ ] Render streamed assistant responses, thinking/tool-call blocks, and command outputs into a read-only Markdown split (`filetype=markdown`, `modifiable=false`) with full Vim scrollback (`gg`/`G`, `/`, visual yank) and foldable tool blocks (`za`).
  - [ ] Automatically open `vim.ui.select` (or `vim.ui.input` for open-ended prompts) whenever an agent sends a blocking mid-turn RPC request (`session/request_permission` or structured `AskUserQuestion` option lists) so execution never stalls silently.
  - [ ] Emit a non-intrusive `vim.notify` alert on `stopReason: "end_turn"` (for conversational end-of-turn questions) without auto-stealing editor focus, and trigger `:checktime` after file-mutating tool calls so `gitsigns` and open buffers stay in sync.

- [ ] **Dual-Mode Persistent Prompt (`docked` / `float`) & Slash-Command Completion (`lua/acp_agent/prompt.lua`)**
  - [ ] Back the prompt with a persistent hidden Markdown scratch buffer (`bufhidden=hide`), defaulting to a fixed-height **docked** bottom split directly beneath the live ACP chat (`opts.prompt.layout = "docked"`, `<leader>ap` to toggle visibility, auto-opening chat if hidden).
  - [ ] Add `<leader>aP` (plus buffer-local `gm` in Normal mode inside the prompt) to switch seamlessly between `docked` and `float` modes without losing draft text, and synchronize `<leader>ac` so hiding chat cleanly closes an attached docked prompt split.
  - [ ] Add `<leader>aa` (Normal/Visual) to append `@relative/path#Lstart-Lend` into the persistent draft buffer without opening or clearing it.
  - [ ] Wire `/` completion merging ACP `available_commands_update` with custom commands stowed in `ai-harness/`.

- [ ] **Cleanup & Decommission Legacy Bridges**
  - [ ] Remove `opencode.nvim` plugin spec once the custom ACP plugin passes end-to-end verification across all three harnesses.
  - [ ] Remove superseded Tmux bindings (`C-a E`, `C-a a`) from `.tmux.conf` and verify zero keybind collisions.

## 4. Dotfiles Polish & Zero-Error Verification

> **Goal:** Audit, standardize, and test the entire dotfiles repository across Niri, KDE Plasma, Neovim, Tmux, Fish, and terminal utilities so every symlink, keybind, theme, and script works cleanly and portably with zero errors.

- [x] **Symlink, Additional Configs, Packages & Documentation Hygiene**
  - [x] Verify all GNU Stow packages deploy cleanly with zero conflicts or broken symlinks.
  - [x] Validate additional configs (`peaclock`, `satty`) and additional downloads tracked in `README.md`.
  - [x] Ensure `AGENTS.md` and `README.md` accurately reflect current directory structure, prefixes, and package dependencies.

- [x] **Username & Path Portability**
  - [x] Audit the entire repository (`grep -rn "/home/julio"`) and replace any hardcoded home paths in configs, `.desktop` files, `obsidian.nvim` settings, and scripts with `$HOME`, `~`, or XDG variables (`$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`).

- [x] **Shell, Multiplexer & Editor Health**
  - [x] Run `:checkhealth` in Neovim (LazyVim) and resolve all warnings, missing providers, or broken lazy plugin specs.
  - [x] Verify Fish shell startup time, `keychain` SSH/GPG agent loading, `sesh` + `fzf` session switching (`C-a C-a`), and Vi keybindings.
  - [x] Confirm consistent Tokyo Night theming and Nerd Font rendering across Kitty, Noctalia, Tmux, LazyVim, Yazi, Zathura, `imv`, `mpv`, `peaclock`, `satty`, Oh My Posh, and Vimium C.

- [x] **Keybind Conflict, Git Hook & Script Validation (`dotfiles/.local/bin/*`)**
  - [x] Audit global and app-level keybindings (Niri, Tmux `C-a`, Neovim, Fish, Yazi) for collisions or dead mappings.
  - [x] Add a `.git/hooks/pre-commit` check (and setup helper) that runs `shellcheck` on `.local/bin/*`, validates Lua formatting (`stylua --check`), and blocks accidental commits of local tokens or machine-specific state files.
  - [x] Audit all scripts in `dotfiles/.local/bin/*`: remove redundant or unused scripts, fix bugs/hardcoded paths, and verify executable permissions and clean `shellcheck` output.
  - [x] Refactor `dotfiles/.local/bin/to_resolve` so it stream-copies video (`-c:v copy`) and converts only AAC audio tracks into DaVinci Resolve-compatible uncompressed PCM (`-c:a pcm_s16le` / `pcm_s24le` in a `.mov` container, skipping files without AAC audio), while preserving the `-d` flag to replace/delete the original file and live `ffmpeg` progress output.