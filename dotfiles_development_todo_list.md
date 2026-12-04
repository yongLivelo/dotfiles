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

## 2. Lean AI Harness & Unified Neovim ACP Plugin

> **Goal:** Standardize skills and commands across `opencode`, `claude`, and `agy` via GNU Stow, and replace `opencode.nvim` with a single custom Neovim ACP (Agent Client Protocol) client plugin featuring a persistent floating prompt scratchpad, native Markdown live-chat buffer with full scrollback, and seamless session switching shared with the standalone CLI TUIs.
> **Detailed Spec:** See [`custom_neovim_acp_plugin_architecture_execution_plan.md`](./custom_neovim_acp_plugin_architecture_execution_plan.md) for architecture, module breakdown, and verification steps.

- [ ] **Agent Verification Gate: Audit Section 1 & Prior Section 2 Work**
  - [ ] Double-check the previous agent's Yazi undo/redo + clipboard image plugin implementation for edge cases, Wayland (`wl-clipboard`) behavior, and clean Lua structure.
  - [ ] Double-check existing `gitsigns.nvim` and `lazygit` configurations (previously touched by AI) to ensure hunk navigation, staging/resetting, and buffer auto-reloading (`autoread` / `checktime`) work seamlessly.
  - [ ] Audit existing `<leader>ay`, `opencode.nvim` config, `.tmux.conf` (`C-a E`, `C-a a`), and Section 4 hooks/scripts to ensure clean handoff and no conflicting keybinds before deprecating `opencode.nvim`.

- [ ] **Unified Harness Stow Package (`ai-harness/`)**
  - [ ] Create a single canonical directory in `~/dotfiles/ai-harness/` for shared **skills** (`ponytail`, `superpowers`, ADAPT review templates) and **slash commands**, symlinked via GNU Stow to `~/.config/opencode/`, `~/.claude/`, and `~/.config/agy/`.
  - [ ] Standardize fallback CLI keybindings across `opencode`, `claude`, and `agy` (`Ctrl+e`, `Ctrl+p` / `Ctrl+n`, Vi mode) for standalone terminal sessions.

- [ ] **Custom Neovim ACP Plugin (`lua/acp_agent/` + `lua/plugins/acp_agent.lua` in dotfiles)**
  - [ ] **Prerequisites & Verification:** Verify `opencode acp`, `agy acp`, and `claude-agent-acp` work over stdio JSON-RPC (`initialize` -> `session/new`).
  - [ ] **ACP Client Transport (`acp.lua`):** Build `vim.system` stdio JSON-RPC 2.0 handler supporting harness switching (`opencode`, `claude`, `agy`), `session/new`, `session/list`, `session/load`, `session/prompt`, `session/update`, `session/cancel`, and `session/request_permission`.
  - [ ] **Cross-TUI Session Management (`<leader>as` / `<leader>an`):** Default to a fresh session on launch/harness switch, implement `<leader>as` (`vim.ui.select`) to list and replay (`session/load`) any session created in Neovim or the standalone `opencode` / `claude` / `agy` TUIs for `cwd`, and add `<leader>an` to start a clean session on demand.
  - [ ] **Live Markdown Chat Buffer (`chat.lua`):** Render streaming assistant text, replayed history chunks, and foldable/fenced tool-call & process blocks into a non-file Markdown split (`filetype=markdown`, `modifiable=false`) with full Vim scrollback (`gg`/`G`, `/`, visual yank, `za`).
  - [ ] **Interactive Question/Permission Popups (`ui.lua`):** Auto-open `vim.ui.select` / `vim.ui.input` for blocking mid-turn RPC requests (`session/request_permission`, structured choice prompts), emit non-intrusive `vim.notify` alerts on `end_turn` so `<leader>ap` stays manual and focus-safe, and rely on `gitsigns` + `lazygit` for diff review.
  - [ ] **Persistent Floating Prompt Popup (`prompt.lua`):** Implement a toggleable floating window backed by a `bufhidden=hide` Markdown scratch buffer so drafts survive window toggles, session switches (`<leader>as`), and harness switches (`<leader>ah`).
  - [ ] **Context Capture & Slash-Command Autocomplete:** Wire visual/normal mode context appending (`@relative/path#Lstart-Lend` directly into the hidden draft buffer) and `/` autocomplete merging ACP `available_commands_update` with stowed `ai-harness/` commands.
  - [ ] **Cleanup & Migration:** Remove `opencode.nvim` and retire redundant Tmux scrollback/popup workarounds (`C-a E`, `C-a a`) once the native Neovim ACP workflow passes verification.

- [x] **Previous Lightweight Neovim Context & Tmux Helpers (Superseded by ACP Plugin above — Keep Until Migration Complete)**
  - [x] Add a minimal LazyVim keymap (`<leader>ay` in Normal/Visual mode) to yank `@relative/path#Lstart-Lend` directly to the system clipboard for pasting into your AI Tmux pane.
  - [x] Keep `opencode.nvim` configured for quick in-editor queries without building custom MCP/RPC bridges.
  - [x] Add a `C-a E` binding in `.tmux.conf` to capture pane scrollback into a temporary Neovim buffer (`q` to close) for easy searching and copying of AI outputs.
  - [x] Add an optional `sesh` Fish window layout or Tmux popup binding (`C-a a`) launching `<active_harness> -c` in the current project root.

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