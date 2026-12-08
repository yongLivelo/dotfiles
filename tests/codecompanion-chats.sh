#!/bin/bash

# CodeCompanion chat switching (.config/nvim/lua/plugins/codecompanion.lua) in headless Neovim:
# the agent bar on the chat window only while two chats are open, <C-^> between chats, the zoom tab
# (:CodeCompanionZoom in and out), and an unsent prompt saved on quit and put back by
# <leader>ac in a fresh Neovim, even after a throwaway chat in a Neovim that never restored.
# Needs the Neovim config with CodeCompanion and `opencode` installed.
# usage: tests/codecompanion-chats.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/cc-chats-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/project" "$work/state"

cat >"$work/switch.lua" <<'LUA'
vim.notify = function() end
local out = {}
local function key(k) vim.api.nvim_feedkeys(vim.keycode(k), "mx", false) end
local function bar()
  local win = require("codecompanion").last_chat().ui.winnr
  local wb = vim.wo[win].winbar
  vim.g.statusline_winid = win -- set by a real redraw, not by nvim_eval_statusline
  return wb ~= "" and vim.api.nvim_eval_statusline(wb, { winid = win, use_winbar = true }).str or ""
end
vim.cmd("vsplit") -- a code window beside the chat, as in normal use
vim.cmd("CodeCompanionChat adapter=opencode")
local first = require("codecompanion").last_chat()
table.insert(out, "[" .. vim.wo[first.ui.winnr].winbar .. "]") -- one chat: no bar
vim.cmd("CodeCompanionChat adapter=opencode")
local second = require("codecompanion").last_chat()
local function shown()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local b = vim.api.nvim_win_get_buf(w)
    if b == first.bufnr then return "first" elseif b == second.bufnr then return "second" end
  end
  return "none"
end
table.insert(out, (bar():gsub("%s+$", "")))
vim.api.nvim_set_current_win(second.ui.winnr)
key("<C-^>")
table.insert(out, shown())
vim.api.nvim_set_current_win(first.ui.winnr)
key("<C-^>")
table.insert(out, shown())
-- zoom in: the chat alone in a new tab; zoom out: back in the first tab's pane
vim.cmd("CodeCompanionZoom")
table.insert(out, ("%d tabs, %d windows, %s"):format(#vim.api.nvim_list_tabpages(), #vim.api.nvim_tabpage_list_wins(0), shown()))
vim.cmd("CodeCompanionZoom")
table.insert(out, ("%d tabs, %d windows, %s"):format(#vim.api.nvim_list_tabpages(), #vim.api.nvim_tabpage_list_wins(0), shown()))
-- an unsent prompt in the shown chat, saved on quit (no LazyVim session is active here)
vim.api.nvim_buf_set_lines(second.ui.input.bufnr, 0, -1, false, { "half-written", "question" })
-- closing the other chat leaves one: the bar goes away
first:close()
vim.wait(500)
table.insert(out, "[" .. vim.wo[second.ui.winnr].winbar .. "]")
vim.fn.writefile(out, vim.env.OUT)
vim.cmd("qa!")
LUA

# a throwaway chat in a Neovim that never restored: quitting must not forget the saved record
cat >"$work/throwaway.lua" <<'LUA'
vim.notify = function() end
vim.cmd("CodeCompanionChat adapter=opencode")
vim.cmd("qa!")
LUA

cat >"$work/restore.lua" <<'LUA'
vim.notify = function() end
vim.api.nvim_feedkeys(vim.keycode(" ac"), "mx", false) -- no chat open yet: restores the saved ones
vim.wait(3000, function()
  local chat = package.loaded["codecompanion"] and require("codecompanion").last_chat()
  return chat and chat.ui.input:get_prompt() ~= ""
end)
local chat = require("codecompanion").last_chat()
vim.fn.writefile({ chat.ui.input:get_prompt():gsub("\n", "|"), tostring(chat.ui:is_visible()) }, vim.env.OUT)
vim.cmd("qa!")
LUA

cd "$work/project" || exit 1
export XDG_STATE_HOME="$work/state"
# no $TMUX, so the test never sets the real workmux window status
OUT="$work/out" timeout 60 env -u TMUX nvim --headless -c "luafile $work/switch.lua" >/dev/null 2>&1
timeout 60 env -u TMUX nvim --headless -c "luafile $work/throwaway.lua" >/dev/null 2>&1
OUT="$work/out2" timeout 60 env -u TMUX nvim --headless -c "luafile $work/restore.lua" >/dev/null 2>&1
mapfile -t got <"$work/out" 2>/dev/null
mapfile -t again <"$work/out2" 2>/dev/null
source "$repo/tests/lib.sh"
check "[]" "${got[0]:-}" 'one chat: no agent bar'
check " OpenCode  OpenCode" "${got[1]:-}" 'two chats: the agent bar lists both'
check "first" "${got[2]:-}" '<C-^> flips to the previous chat'
check "second" "${got[3]:-}" '<C-^> again flips back'
check "2 tabs, 2 windows, second" "${got[4]:-}" 'zoom puts the chat and its prompt alone in a new tab'
check "1 tabs, 4 windows, second" "${got[5]:-}" 'zoom again closes that tab and shows the chat in its pane'
check "[]" "${got[6]:-}" 'closing the other chat removes the bar'
check "half-written|question" "${again[0]:-}" 'the unsent prompt is back after a restart (and a throwaway chat in between)'
check "true" "${again[1]:-}" 'its chat is shown'

[ "$fails" = 0 ] && echo "ok: codecompanion chats"
exit "$fails"
