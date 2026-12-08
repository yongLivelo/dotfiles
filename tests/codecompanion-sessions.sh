#!/bin/bash

# The AI session picker (session_picker in .config/nvim/lua/plugins/codecompanion.lua) in headless
# Neovim: <leader>ao lists the open chats numbered like the agent bar, <Tab> selects, <C-x> closes
# the selected chats and the picker comes back with the list rebuilt, <CR> shows a chat, and
# <C-d> on a new chat (no saved session yet) deletes nothing.
# Needs the Neovim config with CodeCompanion and `opencode` installed.
# usage: tests/codecompanion-sessions.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/cc-sessions-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/project" "$work/state"

cat >"$work/t.lua" <<'LUA'
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end
local out = {}
local function key(k) vim.api.nvim_feedkeys(vim.keycode(k), "mx", false) end
local function picker()
  local p
  vim.wait(3000, function()
    p = Snacks.picker.get()[1]
    return p ~= nil and #p:items() > 0
  end)
  return p
end
local function texts(p)
  return table.concat(vim.tbl_map(function(item) return item.text end, p:items()), " | ")
end
vim.cmd("CodeCompanionChat adapter=opencode")
local first = require("codecompanion").last_chat()
vim.cmd("CodeCompanionChat adapter=opencode")
local second = require("codecompanion").last_chat()
vim.cmd("wincmd t")
key(" ao")
local p = picker()
table.insert(out, texts(p))
-- select chat 1 (the list starts on it) and close it
p.list:select(p:items()[1])
p:action("close_chats")
vim.wait(500)
p = picker()
table.insert(out, #require("codecompanion.interactions.chat").buf_get_chat() .. " open; " .. texts(p))
-- a new chat has no saved session: <C-d> deletes nothing
p:action("delete_sessions")
vim.wait(300)
table.insert(out, notes[#notes] or "")
-- <CR> shows the remaining chat
key(" ao")
p = picker()
p:action("confirm")
vim.wait(300)
table.insert(out, tostring(second.ui:is_visible() and vim.api.nvim_win_get_buf(0) == second.bufnr))
vim.fn.writefile(out, vim.env.OUT)
vim.cmd("qa!")
LUA

cd "$work/project" || exit 1
XDG_STATE_HOME="$work/state" OUT="$work/out" timeout 60 env -u TMUX nvim --headless -c "luafile $work/t.lua" >/dev/null 2>&1
mapfile -t got <"$work/out" 2>/dev/null
source "$repo/tests/lib.sh"
check "open OpenCode new session  | open OpenCode new session " "${got[0]:-}" '<leader>ao lists both open chats'
check "1 open; open OpenCode new session " "${got[1]:-}" '<C-x> closes the selected chat and the list is rebuilt'
check "Nothing to delete (a new chat has no saved session yet)" "${got[2]:-}" '<C-d> on a new chat deletes nothing'
check "true" "${got[3]:-}" '<CR> shows the chat'

[ "$fails" = 0 ] && echo "ok: codecompanion sessions"
exit "$fails"
