# dotfiles

Managed with GNU Stow. Repo root mirrors `$HOME`.

## Stow

```bash
stow --no-folding .           # symlink everything into $HOME, file by file
stow --no-folding --delete .  # remove symlinks
```

`--no-folding` matters: without it, a fresh home with no `~/.local` gets that whole directory as one symlink into the repo, and program state (Neovim plugins, installers) then lands in git.

`.stow-local-ignore` excludes `.git`, `.gitignore`, `.githooks`, the root `AGENTS.md` (`^/AGENTS\.md$`, so the agents' own `AGENTS.md` files in subfolders are still stowed) and the root `CLAUDE.md` (a link to it, `^/CLAUDE\.md$`), `README.md`, `others/`, and `tests/` — anything there is **not** symlinked into `$HOME` (e.g. `others/` holds backgrounds and misc files, never stowed; README §5 "Files in `others/`" says how to import each one, so a new file there gets a line in it).

## Config layout

| Path | What |
| --- | --- |
| `.config/fish/` | Fish shell (vi mode, `jk` to exit insert, oh-my-posh, zoxide, fzf, keychain); syntax colors from `themes/tokyonight.theme` (tokyonight.nvim extras, "night"); the oh-my-posh prompt (`theme.json`) uses the same palette |
| `.config/nvim/` | Neovim (LazyVim); Lua formatted with stylua (`stylua.toml`); `agent-bin/workmux` goes first on the `PATH` of the agents it starts and mutes their workmux status hooks |
| `.config/kitty/` | Kitty terminal (JetBrains Mono, noctalia theme) |
| `.config/niri/` | Niri WM (noctalia bar) |
| `.config/noctalia/` | Noctalia desktop shell (Tokyo-Night theme) |
| `.config/yazi/` | Yazi file manager with custom plugins/flavors (`action-history.yazi`, `sys-clipboard.yazi`, `zoxide-add.yazi`, vendored `compress.yazi`); `keymap.toml` binds `u`/`U` to unified undo/redo, `a` to tracked creation and `c` `a` `a` to archive the selection |
| `.config/btop/` | Btop system monitor |
| `.config/sesh/` | Sesh session manager config + window scripts |
| `.agents/` | Shared AI agent library (see "AI agents" below): `AGENTS.md` (global rules for all four agents: never commit unless asked, no AI co-author lines, check work for real, parallel work in worktrees), your own skills, `skills/<name>/SKILL.md` (including `push`) |
| `.config/opencode/` | OpenCode config (see below) |
| `.claude/` | Claude Code: `settings.json` (workmux + `agent-notify` hooks, `custom:tokyonight` theme), `themes/tokyonight.json`, `keybindings.json` (`ctrl+e` external editor), `enabledPlugins` (superpowers, ponytail), `attribution` off (no co-author trailer or PR footer) |
| `.gemini/antigravity-cli/` | Antigravity CLI (`agy`) settings (`editorMode: "vim"`, `vimInsertFirst: true`, `tokyo night`) and keybindings (`ctrl+e` -> `edit.open_editor`) |
| `.gemini/config/` | agy global customizations: `hooks.json` (workmux status + `desktop-notify` Stop hook), `mcp_config.json` (MCP servers), `skills/` (untracked links made by `agent-skills-link`) |
| `.codex/` | Codex CLI: `config.toml` (`notify` -> `agent-notify`, Tokyo Night theme, `ctrl-e` external editor), `themes/tokyonight.tmTheme` (tokyonight.nvim extras) |
| `.config/zathura/` | Zathura document viewer (Tokyo-Night theme) |
| `.peaclock/` | Peaclock terminal clock/timer/stopwatch config (Tokyo-Night palette) |
| `.config/imv/` | imv image viewer (Tokyo-Night palette, vi binds) |
| `.config/mpv/` | mpv media player (Wayland, hardware decoding, JetBrains Mono OSD, screenshots to `~/Pictures/Screenshots` like niri and satty) |
| `.config/environment.d/` | User session environment variables (`fzf.conf` sets Tokyo-Night `FZF_DEFAULT_OPTS` for portals/GUI-launched apps; `terminal.conf` sets `TERMINAL=kitty` explicitly so Noctalia uses kitty for `Terminal=true` apps instead of relying on auto-detection) |
| `.config/xdg-desktop-portal/` | Portal backend preferences (`niri-portals.conf` routes `FileChooser` to `termfilechooser`) |
| `.config/xdg-desktop-portal-termfilechooser/` | Terminal file chooser config (`config` deriving terminal from `$TERMINAL`, falling back to Kitty, for Yazi) |
| `.config/*-mimeapps.list` | Default applications (`niri-mimeapps.list`: imv for images, zathura for PDF, mpv for video; `kde-mimeapps.list`: Gwenview for images, Okular for PDF, Haruna for video) |
| `.local/bin/` | Scripts: `agent-notify` (desktop alert for agent hooks; never fails its caller; silent under `AGENT_NOTIFY=off`, which Neovim sets for the agents it starts), `agent-skills-link` (links every `~/.agents/skills` skill into Claude's and agy's skill folders), `godot-nvim` (Godot external editor), `to_resolve` (stream-copy video and convert non-PCM audio to PCM for Resolve Studio), `trash-undo` / `trash-redo` (restore or re-trash the last deleted batch), `sesh-term` (sesh picker; `--popup` draws it via `fzf-tmux`), `vscode-task-gen` (generates `.vscode/tasks.json`) |
| `.local/share/applications/` | Launchers (`com.blackmagicdesign.resolve.desktop`, `nvim.desktop`, `cava.desktop`, `peaclock.desktop`); the terminal ones run in Kitty |
| `.config/tmux/` | Tmux helper scripts: `scrollback.sh` (`C-a E`) and the workmux popup menu helpers |
| `.config/workmux/` | Workmux config (theme, agent defaults; a new worktree window opens Neovim with its saved session and AI chats) |
| `.tmux.conf` | Tmux (tpm plugins, workmux bindings/menu) |

## Notable non-defaults

- Tmux prefix is `C-a` (not `C-b`); press `C-a C-a` to open the sesh+fzf session picker
- In tmux, `prefix+w` opens the workmux menu (add/open/remove/close/dashboard/sidebar); `C-s` opens the workmux dashboard, `C-t` toggles the workmux sidebar, `C-a E` opens the pane's full scrollback in a Neovim popup with its colors (baleia.nvim) and whole, searchable lines (`q` closes), and `C-a A` opens an AI CLI popup in the current directory
- Tmux sets `allow-passthrough on` so Kitty graphics (`snacks.image`) reach the terminal
- Outside tmux, Ctrl-A in fish also opens the sesh picker
- In fish vi modes, `Ctrl-Y` runs `y` (yazi, auto-cd on exit) and `Ctrl-Z` runs zoxide's interactive `cdi` picker; both repaint the oh-my-posh prompt afterwards
- Sesh sessions are defined in `.config/sesh/sesh.toml`; window layouts are fish scripts in `.config/sesh/scripts/*.fish` (`general.fish`: a `console` window with two shells and an `editor` window running Neovim with the restored session and its AI chats via `:CodeCompanionRestore`, or a new chat; workmux worktree windows open the same Neovim with chats; an agent in a tmux pane comes from `C-a A`)
- Godot socket pinning lives in a virtual lazy.nvim spec at `.config/nvim/lua/plugins/godot.lua` (no repo, runs at startup); `options.lua` only sets `vim.g.root_spec`
- `n` aliases `nvim`; `y` opens yazi and auto-cds on exit
- In niri, `Print` / `Shift+Print` / `Ctrl+Print` screenshot a region / all screens / the focused monitor into Satty, and `Alt+Print` opens the clipboard image in Satty to edit it again
- `ls` aliases `eza`
- `imv` aliases `imv-dir` (opens directory so arrow keys cycle images); `Ctrl-r` rotates 90° clockwise and `Ctrl-Shift-R` 90° counter-clockwise
- `cd` aliases `zoxide`
- `EDITOR` is `nvim`
- In Neovim, `Ctrl-C` in normal mode quits, `Ctrl-Alt-C` closes the window (`<cmd>q<cr>`; refuses on unsaved changes), and `Ctrl-Shift-C` in normal, insert or visual mode saves and quits (`<cmd>wqa<cr>`); Kitty unbinds its `kitty_mod+c` copy shortcut and tmux sets `extended-keys on` so the shift modifier survives
- In Neovim, `Ctrl-Alt-U`/`Ctrl-Alt-D` scroll half a page (same keys as the agent CLIs)
- In Neovim, the tabline is hidden by default (`lua/plugins/bufferline.lua` turns off bufferline's auto show/hide, which would re-show it on every new buffer); LazyVim's `<leader>uA` toggles it
- In Neovim, `<leader>ay` in normal or visual mode yanks `@relative/path#Lstart-Lend` (or `#Lline`) to the system clipboard for AI prompts
- In Neovim, CodeCompanion (`.config/nvim/lua/plugins/codecompanion.lua`) chats with ACP agents in a right-hand pane (60% wide), the history read-only above a separate prompt split. Meant for one main agent per Neovim plus a side chat now and then (parallel tasks go in workmux worktrees). README §5 "AI agents" is the user guide; the comments in `codecompanion.lua` explain each mechanism; its plain parts live beside it in `lua/` (`ai_chat_files.lua` `@` completion, `ai_questions.lua` agent question popups, `ai_usage_limit.lua` reset-time parsing), testable without an agent (`tests/ai-modules.sh`).
  - Keys: `<leader>ac` toggle the chat (the first time, it reopens this project's saved chats), `<leader>aa` (visual) add the selection, `<leader>an` new OpenCode chat, `<leader>ah` new chat with a chosen agent, `<leader>as` session picker (every agent's sessions for `:pwd`, TUI ones too; `<Tab>` selects, `<CR>` opens, `<C-x>` closes, `<C-d>` deletes), `<leader>ao` the same picker with only the open chats, `<leader>af` find a prompt, `<leader>ap` action palette, `<leader>az` (`:CodeCompanionZoom`) zoom toggle, `<leader>a1`..`<leader>a9` jump to chat N (`<leader>1`..`9` are Harpoon's), `<leader>ab` agent bar off/on. In a chat: `<C-p>`/`<C-n>` jump between answers, or recall prompts in an empty prompt; `<C-^>` the previous chat, `]a`/`[a` cycle (chat buffers only: in code they stay LazyVim's parameter jumps); `Esc` `Esc` stops the agent; `ga` switches agent. In the prompt: `/` the agent's commands and skills, `@` files and folders (`lua/ai_chat_files.lua`), `\` CodeCompanion's commands, `&` its tools. The dashboard's `a` runs `:CodeCompanionRestore` and zooms.
  - Agents run with `AGENT_NOTIFY=off` and `.config/nvim/agent-bin/` first on `PATH` (its `workmux` turns `set-window-status`/`register-agent` into no-ops): Neovim sends their desktop alerts and sets the workmux window status itself.
  - Claude chats start with `CLAUDE_CODE_ENTRYPOINT=nvim-acp`, so `claude --resume` lists them (it hides sessions marked `sdk-*`).
  - CodeCompanion's rules are off (`rules.opts.chat.enabled = false`): the agents read `AGENTS.md`/`CLAUDE.md` themselves.
  - Saved chats: on quit, each used chat's agent, session and unsent draft go to `stdpath("state")/codecompanion-chats/<cwd>.json`. A Neovim replaces only the entries it reopened itself and keeps the rest, so a side chat, a `:cd` before quitting, or a second Neovim that restored the same folder never drops another's chats.
  - Usage limit: a turn that fails on a usage limit gets "continue" a minute after the reset, unless you write in the chat first. The time is read from the error as local time (Claude's "…limit · resets 7pm" or "resets Dec 9, 3am", Codex's "…try again at 3:45 PM."); a limit that gives no time (agy's "You have exhausted your quota on this model.") is retried every 30 min.
- In Neovim, Markdown files are never linted (`nvim-lint` spec in `lua/plugins/myplugins.lua` empties LazyVim's markdownlint-cli2 for `markdown`/`markdown.mdx`), and `lua/config/autocmds.lua` turns spell and diagnostics off in every Markdown buffer
- `:checkhealth lazy` is clean because `rocks = { enabled = false }` in `lua/config/lazy.lua` (no plugin needs a luarock at runtime)
- Restow with `stow --no-folding --restow .`; `git config core.hooksPath .githooks` enables the hooks (stylua for nvim and yazi Lua, script syntax check plus `shellcheck` when installed, secret/state guard)
- In Neovim, `snacks.image` is enabled for inline image previews in markdown/buffers via Kitty graphics
- Noctalia applies Tokyo-Night themes to btop, kitty, niri, yazi, GTK, Qt, and more (wallpaper path in `.config/noctalia/noctalia-config.toml` points to `others/backgrounds/`)
- In yazi, `d` trashes (recoverable) and `D` deletes permanently; `u`/`U` run unified undo/redo (`action-history.yazi`) across create (`a`), rename, move, paste and trash, shared by every yazi window (with no history left, `u` falls back to `trash-undo`, which `U` can redo; a permanent delete, or an entry whose files are gone since, is reported and dropped); `y`/`x` copy yanked files to the system clipboard and `<C-p>` pastes files or clipboard images (`sys-clipboard.yazi`, Linux only: `wl-copy`/`wl-paste` or `xclip`; an overwritten file goes to the trash, and `u` on that paste puts it back); `c` `a` `a` archives the selection (`compress.yazi`). Each plugin's comments explain its edge cases.
- `fisher` and `nvm.fish` are vendored in `.config/fish/` (`fish_plugins` lists them) so a fresh stow gives a working shell offline; `fisher update` rewrites those tracked files — shortcut: the vendored copies go stale, delete them and let `fisher update` install on rebuild if that becomes a problem
- Resolve Studio on Linux doesn't decode AAC, Opus or Vorbis audio, so `to_resolve` stream-copies video and converts non-PCM audio to PCM (in place for `.mov/.qt/.mkv`, otherwise to a same-name `.mov`, `.mkv` for AV1/VP8/VP9, `.wav` for audio-only); it never replaces an existing file (it may be your master), and `-d` deletes originals (never when that would lose an undecodable audio track, a data track such as telemetry or an m4a's chapters, an mp3's chapters, or cover art; those also block an in-place rewrite). Its header and comments cover the rest; keep backups

## AI agents

Four CLIs share one setup: OpenCode, Claude Code, Antigravity (`agy`) and Codex.

- Rule: before changing any harness's setup (a setting, keybinding, hook, plugin, MCP server, skill, theme, rule), ask me whether it's for all four or only the one(s) named, unless my request already says ("all harnesses", "only Claude"). Then make it in the same change for every harness chosen, and update this table and the README to match (a one-harness-only setting says so in the table). If a chosen harness can't do it, say so and note it in its table cell.

| What | OpenCode | Claude Code | agy | Codex |
| --- | --- | --- | --- | --- |
| Global rules | `AGENTS.md` → `.agents/AGENTS.md` | `CLAUDE.md` → `.agents/AGENTS.md` | `.gemini/config/AGENTS.md` → `.agents/AGENTS.md` | `AGENTS.md` → `.agents/AGENTS.md` |
| Skills | `~/.agents/skills` (native) | `agent-skills-link` → `~/.claude/skills` | `agent-skills-link` → `~/.gemini/config/skills` | `~/.agents/skills` (native) |
| Plugins (superpowers, ponytail) | npm plugins in `opencode.jsonc` | `enabledPlugins` in `settings.json` | `agy plugin install` (untracked, see README) | `[plugins]` in `config.toml` |
| MCP (Context7, Playwright, Resolve) | `mcp` in `opencode.jsonc` | `claude mcp add -s user` (`~/.claude.json`, untracked, see README) | `.gemini/config/mcp_config.json` | `[mcp_servers]` in `config.toml` |
| `Ctrl-E` edits | `cli.json` `prompt.editor` | `keybindings.json` `chat:externalEditor` | `keybindings.json` `edit.open_editor` | `tui.keymap.global.open_external_editor` |
| `Ctrl-Alt-U/D` half-page scroll | default `session.half.page.up/down` | `keybindings.json` `Scroll` + `Transcript` contexts | `keybindings.json` `navigation.half_page_up/down` | `tui.keymap.pager` (transcript, `Ctrl-T`) |
| Notifications | `plugins/agent-notify/tui.ts` → `agent-notify` (built-in `attention.notifications` off) | `Stop`/`Notification` hooks → `agent-notify` | `desktop-notify` Stop hook → `agent-notify` | `notify` → `agent-notify` |
| Notifications in Neovim | CodeCompanion → `agent-notify` + workmux | same (its hooks muted by `AGENT_NOTIFY=off` and `agent-bin/workmux`) | same | same |
| Continue after a usage limit | in Neovim only (CodeCompanion) | `autoContinueAtUsageLimit` in `settings.json`; in Neovim, CodeCompanion | TUI can't (no setting); in Neovim, CodeCompanion | TUI can't (no setting); in Neovim, CodeCompanion |
| Tokyo Night | built-in `tokyonight` | `custom:tokyonight` (`themes/tokyonight.json`) | `colorScheme: "tokyo night"` | `themes/tokyonight.tmTheme` |
| Neovim (ACP) | `opencode acp` | `claude-agent-acp` | `agy acp` | `codex-acp` |

- Global rules live in one file, `.agents/AGENTS.md` (never commit or push unless asked, `/push` counts as asking; no `Co-Authored-By`/"Generated with" lines; check work the way I use it and say what wasn't checked; parallel work in its own worktree); each agent's global rules file is a symlink to it in the repo (`.claude/CLAUDE.md`, `.config/opencode/AGENTS.md`, `.gemini/config/AGENTS.md`, `.codex/AGENTS.md`), so edit it once.
- Your own skills live in `.agents/skills/<name>/SKILL.md` (frontmatter `name`, `description`); third-party skills (mattpocock's engineering/productivity sets, UI/UX Pro Max) are installed into `~/.agents/skills` but not tracked (see README). After adding, installing or removing any skill, run `agent-skills-link`: Claude and agy only read their own folders (agy's `skills.json` rejects `~` and relative paths), and mattpocock's `code-review` is not linked into Claude because it would shadow the built-in `/code-review`. OpenCode also scans `~/.claude/skills`, so it sees those skills twice under one name; that is harmless.
- Slash commands are skills too (`/push` is `.agents/skills/push`, `disable-model-invocation: true` so only you run it): OpenCode, Claude and agy invoke skills as `/name`, Codex as `$name` (plugin skills as `$plugin:name`), so one skill reaches all four.
- superpowers and ponytail come from each harness's own plugin system, not `.agents/` (OpenCode `opencode.jsonc` plugins, Claude `enabledPlugins`, Codex `[plugins]` in `.codex/config.toml`, agy `agy plugin install`); README has the install commands. On Codex, open `/hooks` once and trust ponytail's two hooks.
- agy rewrites `.gemini/antigravity-cli/settings.json` when you change e.g. the model, replacing the symlink with a real file, so the next `stow` reports a conflict: diff the live file against the repo, copy the wanted changes in, delete the live file, restow. Codex and Claude write through their symlinks (plugins, trusted projects, theme), so those changes show up as repo diffs to review and commit.
- workmux (`workmux setup`) writes its own hooks into `.claude/settings.json`, `.gemini/config/hooks.json` and `~/.config/opencode/plugins/workmux-status/` (untracked); let it write them as it likes and keep the `agent-notify` entries; don't add guards to its `workmux` commands (it then counts them as outdated and asks to update them on every `workmux add`). Inside Neovim the chat sets the window status itself, and the agents it starts find `.config/nvim/agent-bin/workmux` first on `PATH`, which turns their status calls into no-ops.

## OpenCode config

- `.config/opencode/opencode.jsonc` configures the default model and plugins (superpowers, ponytail) — no custom instructions, agents, or permission rules live here.
- `.config/opencode/cli.json` holds the TUI settings: `tokyonight` theme, `ctrl+e` editor, and `attention.notifications` off: `plugins/agent-notify/` (a TUI plugin) alerts through `agent-notify` like the other three harnesses, after every turn ("Turn finished" / "Failed", none for an interrupted turn) and when OpenCode asks for a permission or an answer, only for sessions whose turn started in that TUI (all TUIs share one background server and see every session's events).
- `.config/opencode/.gitignore` intentionally keeps `node_modules/`, package manifests (`package.json`, lockfiles), `service.json` and `tui.jsonc` out of git; custom plugins added under `plugins/` are tracked, as are `opencode.jsonc`, `cli.json` and the `.gitignore` itself.
- `opencode` is not in Noctalia's `theme.templates.community_ids`, so no theme file is generated here.

## Tests

Each file in `tests/` starts with a comment listing what it checks; run one with `bash tests/<name>.sh` (it prints `ok: …`, or a `FAIL:` line per broken check and exits non-zero).

- They never touch real state: trash, history and saved chats live in a temp folder (`XDG_DATA_HOME`/`XDG_STATE_HOME`; the trash one under `$HOME/.cache`, since gio only trashes onto the home filesystem), and the Neovim ones run without `$TMUX`.
- The CodeCompanion ones need `opencode` installed; `to_resolve.sh` needs ffmpeg and takes about 1.5 minutes.
- `tests/ai-modules.sh` runs the plain AI chat modules with `nvim -l` (no plugins, no agent, under a second).
- `tests/lib.sh` holds the shared `check`/`present` helpers; `yazi-plugins.sh` runs the two `yazi_*.lua` self-checks with plain `lua`.
- None are stowed (`^tests` in `.stow-local-ignore`).

## Docs

`README.md` is the rebuild-from-scratch guide (package lists, install steps); this file is the map for working on the repo. Whenever a change adds, renames, or removes a config, script, or keybind, update **both** files in the same commit.
