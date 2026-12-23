---
name: nvim-subagents
description: Subagents as Neovim CodeCompanion chats, the default way to dispatch work. Use when orchestrating, coordinating or fanning out tasks to subagents or worktree agents (the coordinator skill, `workmux add`), unless the user asks for terminal CLI agents.
---

# Neovim subagents

Each subagent is a CodeCompanion chat in its own Neovim, in its own workmux worktree. The user can
watch and take over any of them at the desk (that Neovim's one chat) or from the Agent
Console phone app. This replaces how the `coordinator` skill spawns, sends to and reads its agents;
its prompt-file rules and its monitor → review → merge loop stay as they are.

The chats are driven through Agent Console's HTTP API on `127.0.0.1:7681` (the source is
`~/Projects/agent-console`, `server.js`). Define these once per shell:

```bash
api() { curl -s -H 'Content-Type: application/json' ${2:+-d "$2"} "localhost:7681/api/$1"; }
json() { node -e 'process.stdout.write(JSON.stringify({ text: require("fs").readFileSync(process.argv[1], "utf8") }))' "$1"; }
```

If `api nvims` doesn't return a JSON list, Agent Console is down: tell the user
(`systemctl --user status agent-console`) and ask before falling back to CLI agents.

## Spawn

For each task, after writing all prompt files as `coordinator` says:

1. **Worktree**: `workmux add <handle> -b --parent-session <session>`, with no `-p`/`-P`. workmux's
   `panes` config starts Neovim there, so a prompt would only be stored, never sent.
2. **Its Neovim**: the pane is `workmux status <handle> --json` → `agents[0].pane_id`. Poll
   `api nvims` every second (up to 30 s) until an entry has that `pane`; its `pid` is the Neovim.
   Then `tmux select-pane -t <pane>`: with `-b`, workmux leaves the shell pane under Neovim
   focused, so the user would land there instead of in the chat.
3. **A chat**: `api nvim/<pid>/new '{"agent":"<agent>"}'` → `{"result":"ok","chat":"<pid>-<bufnr>"}`.
   It replaces the chat that Neovim restored at start (one chat per Neovim); `{"result":"occupied",
   "why":...}` means that chat is busy: show the user `why`, never close it yourself.
   Agents: `opencode`, `claude_code`, `codex`, `agy` (`unknown_agent` when one isn't set up). Use
   the one the user named, else workmux's `agent:` in `~/.config/workmux/config.yaml` (`claude` is
   `claude_code`).
4. **The prompt**: `api chat/<chat>/send "$(json prompt.md)"` → `{"result":"ok"}`.

Keep a table of handle → chat id: every later call addresses the chat id. It lasts while that
Neovim runs.

## Monitor, read, answer

| coordinator says | do instead |
| --- | --- |
| `workmux wait` / `workmux status` | the same: Neovim sets its window's workmux status (`working`, `waiting`, `done`) |
| `workmux capture <handle>` | `api chat/<chat>`: `status`, `messages` (the last 40, `role` `user` or `llm`, `text`) and `popup` |
| `workmux send <handle> "<text>"` (incl. `/merge`) | `api chat/<chat>/send "$(json file.md)"`; a message sent during a turn is queued until it ends |
| interrupt | `api chat/<chat>/stop '{}'` (the body makes it a POST) |

A `waiting` agent has a `popup`: an approval or a question, `{ id, kind: "select" | "input",
prompt, question, choices: [{ index, label }] }`. Show it to the user; answer only what they
approve, with `api chat/<chat>/answer '{"popup":<id>,"index":<index>}'` (a choice) or
`'{"popup":<id>,"text":"..."}'` (an `input`). `{"result":"stale"}` means it was already answered
(the user, in Neovim).

## Clean up

After the merge, `workmux remove <handle>` closes its window and Neovim with it.
