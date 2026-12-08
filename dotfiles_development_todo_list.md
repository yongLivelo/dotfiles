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

## 2. Unified AI Harness Config (`opencode` / `claude` / `agy` / `codex`)

> **Goal:** One shared skill/command library, the same editor key, desktop notifications and Tokyo Night theme across every agent CLI.

- [x] **Shared Skills & Slash Commands**
  - [x] Canonical skills live in `.agents/skills/<name>/SKILL.md` (stowed to `~/.agents/skills`): Codex and OpenCode read it natively, Claude and agy through links made by `agent-skills-link` (agy's `skills.json` only takes absolute paths).
  - [x] Slash commands are skills (`.agents/skills/push`), so they reach all four harnesses.
  - [x] superpowers and ponytail installed in every harness through its own plugin system (OpenCode npm plugins, Claude `enabledPlugins`, Codex `[plugins]`, `agy plugin install`).
  - [x] Third-party skills in every harness: mattpocock/skills (engineering + productivity) and UI/UX Pro Max (`uipro init --ai universal --global`), installed into `~/.agents/skills` and linked by `agent-skills-link`.
- [x] **Keybindings**: `Ctrl-E` opens `$EDITOR` in all four (`cli.json` `prompt.editor`, agy `edit.open_editor`, `.claude/keybindings.json`, Codex `tui.keymap.global.open_external_editor`), and `Ctrl-Alt-U`/`Ctrl-Alt-D` scroll half a page in all four plus Neovim (OpenCode's default; Claude `Scroll`/`Transcript`, agy `navigation.half_page_*`, Codex transcript pager, nvim `keymaps.lua`); agy and OpenCode already use `Ctrl-P`/`Ctrl-N` for history/menus.
- [x] **Desktop notifications** (turn finished / needs input):
  - [x] OpenCode: built-in `attention.notifications` in `cli.json` (kitty OSC 99 through tmux `allow-passthrough on`, only when the terminal is unfocused).
  - [x] Claude Code: `Stop` and `Notification` hooks call `agent-notify` next to the workmux hooks.
  - [x] Antigravity: `desktop-notify` `Stop` hook in `.gemini/config/hooks.json`.
  - [x] Codex: `notify` in `.codex/config.toml`.
- [x] **Tokyo Night everywhere**: OpenCode `tokyonight`, agy `tokyo night`, Claude `custom:tokyonight` (`.claude/themes/tokyonight.json`), Codex `.codex/themes/tokyonight.tmTheme`, CodeCompanion via the Neovim colorscheme, fish syntax colors via `.config/fish/themes/tokyonight.theme`.

## 3. Neovim Agent Chat (CodeCompanion over ACP)

> **Goal:** Stay in Neovim: chat with `opencode`, `claude`, `agy` or `codex` in a Markdown buffer with full Vim motions, resume sessions started in the standalone TUIs, and review agent edits with gitsigns/lazygit/diffview. A hand-written ACP plugin was dropped in favour of `olimorris/codecompanion.nvim`.

- [x] **Verification gate**: re-audited Section 1 and 4 (tests, stow, stylua, pre-commit hook, `:checkhealth`) and fixed what had drifted.
- [x] **Adapters** (`.config/nvim/lua/plugins/codecompanion.lua`): `opencode acp` (default), `claude-agent-acp`, `agy acp` (custom adapter), `codex-acp`; each verified end to end except Codex, which needs `codex login` first.
- [x] **Keymaps**: `<leader>ac` toggle chat, `<leader>aa` add selection, `<leader>an` new chat, `<leader>ah` new chat with a chosen agent, `<leader>as` switch session (agent first, then its sessions, including TUI ones; opens in the chat pane, reusing the chat it is already open in; no empty sessions left behind), `<leader>ad` delete a session, `<leader>ap` action palette; `ga` in the chat switches agent, `/acp_session_options` changes model/mode, `\` completes the agent's own commands/skills; a spinner notification shows while the agent works.
- [x] **Prompt split, Esc Esc, question popups, lualine**: prompt in its own split under a read-only chat history; `Esc` `Esc` stops the agent; ACP `elicitation/create` questions (all four advertise form/url elicitation) answered through `vim.ui.select` popups; lualine shows agent · session · folder. Tested end to end with Claude and OpenCode (agy hit its quota, Codex needs `codex login`).
- [x] **Chat UX**: 60% pane; `/` agent commands/skills/MCP prompts, `@` files (attached on send), `\` CodeCompanion commands; `<C-p>`/`<C-n>` prompt recall and answer jumps; `<leader>af` prompt finder; queued-prompt bar; permission popups; tables no longer jump under the cursor; chats restored with LazyVim's session (`:CodeCompanionRestore` in sesh).
- [x] **Agent bar, zoom, alerts, drafts**: winbar listing the open chats when there are two or more (`<leader>a1..9`, `]a`/`[a`, `<C-^>` flips back, `<leader>ab` toggles it), one multi-select session picker (`<leader>as`/`<leader>ao`: open, close, delete), restore in the background with a toast, `<leader>az` zoom tab (dashboard `a`), desktop alerts and workmux status sent by Neovim (agents' own hooks muted with `AGENT_NOTIFY=off`), unsent prompts saved on quit and restored.
- [x] **Buffer sync**: `:checktime` after each finished turn so open buffers and gitsigns pick up agent edits.
- [x] **Cleanup**: removed `opencode.nvim`; kept `C-a E` (scrollback, rewritten as `.config/tmux/scrollback.sh`) and `C-a A` (agent popup) because they are useful outside Neovim.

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
  - [x] `.githooks/pre-commit` blocks secret/state files, runs `stylua --check` on staged nvim and yazi Lua, and syntax-checks scripts (plus `shellcheck` when installed).
  - [x] Audit all scripts in `dotfiles/.local/bin/*`: remove redundant or unused scripts, fix bugs/hardcoded paths, and verify executable permissions and clean `shellcheck` output.
  - [x] Refactor `dotfiles/.local/bin/to_resolve` so it stream-copies video (`-c:v copy`) and converts every non-PCM audio track (AAC, Opus, Vorbis, MP3) to PCM for DaVinci Resolve (`.mov`, `.mkv` for AV1/VP8/VP9 video, `.wav` for audio-only), skipping files already PCM, while preserving the `-d` flag and live `ffmpeg` progress output.
