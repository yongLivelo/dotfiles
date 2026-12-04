# Custom Neovim ACP Plugin Plan (`opencode` / `claude` / `agy`)

> **Context & Multi-Agent Protocol:** Every agent picking up tasks from this plan **must first audit and double-check the previous agent's implementation** (formatting with `stylua --check`, `:checkhealth`, keybind collisions, and functional testing) before writing new modules.

## 1. Objective & Workflow Model

Replace `opencode.nvim` and the two-pane Tmux AI split with a single, self-contained Neovim Lua plugin (~450–600 lines) speaking the **Agent Client Protocol (ACP)** over stdio JSON-RPC 2.0.

```text
┌─────────────────────────────┬─────────────────────────────┐
│ Left Split: Code / Git      │ Right Split: Live ACP Chat  │
│ (Neovim + gitsigns +        │ (filetype=markdown,         │
│  lazygit for diff review)   │  modifiable=false)          │
│                             │                             │
│ 1. Select lines in Visual   │ ## You                      │
│    -> <leader>aa appends    │ Refactor @src/auth.ts#L10-25│
│       context to draft      │                             │
│                             │ ## Claude [Running...]      │
│ 2. Browse files freely      │ > Tool: Read src/auth.ts    │
│    while prompt is hidden   │ > Tool: Edit src/auth.ts    │
│                             │ Here is the updated flow... │
│                             ├─────────────────────────────┤
│                             │ Docked Prompt (<leader>ap)  │
│                             │ (or Float via <leader>aP)   │
│                             │ /review @src/auth.ts#L10-25 │
│                             │ Check edge cases on expiry. │
└─────────────────────────────┴─────────────────────────────┘
```

### Design Boundaries (Leveraging Existing Dotfiles Tools)

- **Diffs:** Do **not** build a custom diff viewer inside the plugin. Rely on `gitsigns.nvim` (inline hunks + `]h`/`[h`) and `lazygit` (`<leader>gg`) to inspect agent edits, plus a lightweight `:checktime` / `autoread` hook so open buffers reload immediately after an agent edits a file.
- **Formatting:** Format all Lua files with `stylua` so the repository's `.git/hooks/pre-commit` check passes on every commit.

## 2. Harness Matrix & Prerequisites

| Harness         | Command Spawned by Neovim                                         | Session Store Sharing               | Standalone TUI Notification Config                                                                  | Notes                                            |
| --------------- | ----------------------------------------------------------------- | ----------------------------------- | --------------------------------------------------------------------------------------------------- | ------------------------------------------------ |
| **OpenCode**    | `opencode acp`                                                    | Native (shared with `opencode` TUI) | `~/.config/opencode/plugins/notify.js` (`session.idle` / `permission.asked` -> `notify-send`)       | Native ACP server over stdio.                    |
| **Agy**         | `agy acp`                                                         | Native (shared with `agy` TUI)      | `~/.gemini/antigravity-cli/settings.json` (`"notifications": true` or `Stop` hook -> `notify-send`) | Native ACP server over stdio.                    |
| **Claude Code** | `claude-agent-acp` (or `npx -y @zed-industries/claude-agent-acp`) | Native (shared with `claude` TUI)   | `~/.claude/settings.json` (`Stop` & `Notification` hooks -> `notify-send`)                          | Official stdio ACP adapter wrapping Claude Code. |

## 3. Module Architecture

Place the plugin inside your Neovim config (`nvim/.config/nvim/lua/acp_agent/` with a lazy spec in `nvim/.config/nvim/lua/plugins/acp_agent.lua`):

### `init.lua` — Public API, Lifecycle & Keymaps

- Manages active harness state (`"opencode" | "claude" | "agy"`), active `sessionId`, prompt layout mode (`opts.prompt.layout = "docked"`, with `"float"` option), and keybindings:
  - `<leader>ap` (Normal): Toggle the prompt window visibility (preserves draft when hidden; defaults to docked split under the chat pane).
  - `<leader>aP` (Normal): Switch prompt layout mode between `"docked"` (bottom split under chat) and `"float"` (centered floating window) on the fly without losing the draft.
  - `<leader>ac` (Normal): Toggle/focus the right-hand live chat split (also closes an attached docked prompt split when hiding chat so no orphaned strip remains).
  - `<leader>aa` (Normal/Visual): Append `@relative/path#Lstart-Lend` into the hidden prompt draft buffer without stealing focus or clearing existing text.
  - `<leader>as` (Normal): Open session switcher (`vim.ui.select`) to resume any prior session from Neovim or the native TUI for the current project (`cwd`).
  - `<leader>an` (Normal): Start a brand-new session (`session/new`) in the active harness and clear the chat buffer.
  - `<leader>ah` (Normal): Switch active harness (`vim.ui.select` over `opencode`, `claude`, `agy`).
  - `<leader>ax` (Normal): Send `session/cancel` to abort an in-flight generation.
- **Startup & switch policy:** Always starts a fresh session (`session/new`) by default on plugin launch or harness switch so old context never leaks unexpectedly, while keeping all past TUI/Neovim sessions one `<leader>as` keypress away. Switching sessions (`<leader>as`) or harnesses (`<leader>ah`) preserves any unsent text in the hidden prompt scratchpad.

### `acp.lua` — Stdio JSON-RPC 2.0 Transport & Session Sync

- Spawns the selected harness via `vim.system({ cmd, ... }, { stdin = true, stdout = ..., stderr = ... })`.
- Buffers partial stdout chunks and parses newline-delimited JSON-RPC frames cleanly.
- Implements core ACP lifecycle and cross-TUI session management:
  1. `initialize` (advertise client capabilities, including `loadSession` support).
  2. `session/new` (pass `cwd = vim.fn.getcwd()` and any MCP servers if configured).
  3. `session/list` (fetch existing sessions for `cwd`—with a fallback scanner over local harness session stores if a harness omits `session/list`).
  4. `session/load` (load a selected `sessionId` shared with the native CLI TUI and stream historical `user_message_chunk`, `agent_message_chunk`, and `tool_call` events into `chat.lua`).
  5. `session/prompt` (send user text + resolved file context).
  6. `session/cancel` (notification to stop active turn).
- Dispatches incoming server notifications (`session/update`, `available_commands_update`) and server-to-client requests (`session/request_permission`, `fs/read_text_file`, `fs/write_text_file` if advertised).
- **Concurrency note:** Because Neovim ACP and the standalone terminal TUIs share the exact same underlying session files, avoid sending active turns to the _same_ `sessionId` simultaneously from both Neovim and a terminal TUI; let a turn finish before resuming that session in the other interface.

### `chat.lua` — Native Markdown Chat Buffer & Process Renderer

- Creates a dedicated scratch buffer (`buftype=nofile`, `bufhidden=hide`, `filetype=markdown`, `modifiable=false`, `wrap=true`).
- Clears and rebuilds cleanly when switching sessions (`session/load` history replay or `session/new`).
- Appends structured sections as `session/update` events arrive:
  - `user_message_chunk`: Renders replayed user turns cleanly during `session/load`.
  - `agent_message_chunk`: Appends streamed text smoothly at the end of the active assistant turn.
  - `agent_thought_chunk` / `tool_call` / `tool_call_update`: Renders tool calls (command, file path, status `in_progress` / `completed` / `failed`, and output) inside fenced/foldable blocks so `za` collapses verbose tool output while keeping full scrollback (`gg`/`G`, `/`, `v` + `y`).
- Triggers `vim.cmd("checktime")` when file-mutating tool calls complete so `gitsigns` and open code buffers update immediately.

### `prompt.lua` — Dual-Mode Persistent Scratchpad (`docked` / `float`) & `/` Completion

- Backed by a single persistent Markdown scratch buffer (`buftype=nofile`, `bufhidden=hide`, `filetype=markdown`) shared across both layout modes:
  - **Docked mode (`opts.prompt.layout = "docked"`, default):** Opens a fixed-height horizontal split (`winfixheight`, e.g., 6–8 lines) directly beneath the right-hand live ACP chat window, keeping the left code/`gitsigns` window full-height. Pressing `<leader>ap` when the chat split is hidden auto-opens the chat split above it.
  - **Floating mode (`"float"`):** Opens a centered floating window (`nvim_open_win`) over your current splits, useful when hiding the chat buffer to maximize code space.
- **Window lifecycle & mode switching:**
  - Closing the window (`q` or `<Esc>` in Normal mode, or `<leader>ap`) only calls `nvim_win_close`; the buffer stays alive in memory so you can inspect code, run `lazygit`, switch sessions (`<leader>as`) or harnesses (`<leader>ah`), and return to the exact draft.
  - `<leader>aP` (and buffer-local `gm` in Normal mode inside the prompt) closes the current prompt window and immediately re-opens the same buffer in the alternate layout (`docked` <-> `float`).
- `<C-s>` or `<CR>` (Normal mode) submits the buffer content via `acp.send_prompt()` and clears the draft only upon confirmed dispatch.
- **Slash-command completion:** Registers a buffer-local `omnifunc` (and optional `blink.cmp` / `nvim-cmp` source) triggered on `/` at the start of a line, merging:
  1. Live commands from ACP `available_commands_update`.
  2. Markdown command files discovered in your stowed `ai-harness/` directory (`~/.config/opencode/commands/`, `~/.claude/commands/`, `~/.config/agy/commands/`).

### `ui.lua` — Interactive Question/Permission Popups, Switchers & Turn Notifications

- **Blocking mid-turn RPC requests (Automatic Popup):**
  - Intercepts `session/request_permission` and structured mid-turn option prompts (e.g., bridged `AskUserQuestion` option lists) and immediately opens `vim.ui.select` with the agent's choices (`Allow once`, `Allow always`, `Reject`, or custom options), writing the JSON-RPC response (`{ outcome = { outcome = "selected", optionId = ... } }`) back to stdin so execution never stalls silently.
  - Supports `vim.ui.input` fallback if an agent/adapter sends an open-ended mid-turn text request.
- **Conversational end-of-turn questions (Focus-Safe Manual Reply & Desktop Alert):**
  - When an agent finishes a turn (`stopReason: "end_turn"`) with a conversational question in the Markdown chat buffer, `ui.lua` emits a non-intrusive `vim.notify` alert (`[<harness>] Ready for reply`)—and optionally triggers `notify-send` when Neovim is unfocused—instead of auto-opening `<leader>ap`, preventing focus theft while you are editing code or inspecting diffs. You toggle `<leader>ap` manually whenever you are ready to answer.
- **Session & Harness Switchers:**
  - Provides `vim.ui.select` pickers for `<leader>as` (displaying session title, relative timestamp, and session ID for `cwd`) and `<leader>ah` (`opencode`, `claude`, `agy`).

## 4. Phased Implementation & Verification Checklist

- [ ] **Phase 0: Prior Work Audit**
  - Verify Section 1 (Yazi plugin), existing `gitsigns.nvim` + `lazygit` configurations, and Section 4 (`stylua`, `pre-commit` hook, `:checkhealth`) before modifying Neovim plugins.
- [ ] **Phase 1: ACP Handshake Spike (`acp.lua`)**
  - Test `opencode acp`, `agy acp`, and `claude-agent-acp` from Neovim Lua (`initialize` -> `session/new` -> single `session/prompt`) and confirm clean process teardown on `VimLeavePre`.
- [ ] **Phase 2: Markdown Chat Renderer, Interactive Popups, Notifications & Session Sync (`chat.lua` + `ui.lua` + `acp.lua`)**
  - Verify streaming chunks, foldable tool blocks, automatic `vim.ui.select` / `vim.ui.input` popups for blocking mid-turn requests, non-intrusive `vim.notify` alerts on `end_turn` (alongside native `notify-send` hooks across OpenCode, Claude Code, and Agy), and `checktime` integration with `gitsigns`.
  - Verify cross-TUI session interoperability: start a session in the standalone `opencode` / `claude` / `agy` TUI, list it via `<leader>as` (`session/list`), replay its history into `chat.lua` via `session/load`, and send a follow-up turn from Neovim (and vice versa).
- [ ] **Phase 3: Dual-Mode Persistent Prompt & Completions (`prompt.lua` + `init.lua`)**
  - Verify docked-by-default bottom split layout under chat, `<leader>aP` / `gm` live toggling between `docked` and `float` with draft preservation, synchronized `<leader>ac` teardown, `<leader>aa` visual context injection (`@path#L1-L2`), `/` command autocomplete from `ai-harness/`, and `<leader>an` fresh session creation.
- [ ] **Phase 4: Decommission Legacy Workarounds**
  - Remove `opencode.nvim` plugin spec and clean up obsolete Tmux bindings (`C-a E`, `C-a a`) once all three harnesses pass end-to-end tests in Neovim.

