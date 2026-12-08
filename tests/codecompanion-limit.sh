#!/bin/bash

# Auto "continue" after a usage limit (continue_after_limit in
# .config/nvim/lua/plugins/codecompanion.lua), in headless Neovim with vim.defer_fn captured: a
# Claude-style "limit · resets 7pm (Asia/Manila)" error schedules "continue" a minute after 19:00,
# which goes out when the timer fires; writing in the chat first cancels it; "7:30am" is read too;
# a reset given with a date is not guessed at.
# Needs the Neovim config with CodeCompanion and `opencode` installed.
# usage: tests/codecompanion-limit.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/cc-limit-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/project" "$work/state"

cat >"$work/t.lua" <<'LUA'
local notes, timers, sent, out = {}, {}, {}, {}
vim.notify = function(msg) table.insert(notes, msg) end
vim.cmd("CodeCompanionChat adapter=opencode")
local chat = require("codecompanion").last_chat()
chat.submit = function(self) table.insert(sent, self.ui.input:get_prompt()) end -- not really sent
local defer = vim.defer_fn
local Handler = require("codecompanion.interactions.chat.acp.handler")
local function fail(msg)
  timers = {}
  vim.defer_fn = function(fn, ms) -- ours wait at least a minute; CodeCompanion sets short ones too
    if ms >= 60000 then table.insert(timers, { fn = fn, ms = ms }) else defer(fn, ms) end
  end
  Handler.new(chat):handle_error(msg)
  vim.defer_fn = defer
end
-- 1: scheduled for 19:01, sends "continue" when it fires
fail("Internal error: You've hit your 5-hour limit · resets 7pm (Asia/Manila)")
local t = os.date("*t"); t.hour, t.min, t.sec = 19, 1, 0
local expect = os.time(t) - os.time(); if expect <= 60 then expect = expect + 86400 end
table.insert(out, notes[#notes]:match("goes out at (%d+:%d+)") or notes[#notes])
table.insert(out, tostring(#timers == 1 and math.abs(timers[1].ms / 1000 - expect) <= 2))
timers[1].fn()
table.insert(out, sent[1] or "nothing sent")
-- 2: writing in the chat first cancels it
chat.ui.input:clear()
fail("You've hit your 5-hour limit · resets 7pm (Asia/Manila)")
require("codecompanion.interactions.chat").submit(chat) -- the class method: you pressed send
timers[1].fn()
table.insert(out, tostring(#sent))
-- 3: minutes and am
fail("You've hit your 5-hour limit · resets 7:30am (Asia/Manila)")
table.insert(out, notes[#notes]:match("goes out at (%d+:%d+)") or notes[#notes])
-- 4: a date is not guessed at
fail("You've hit your weekly limit · resets Dec 9, 3am (Asia/Manila)")
table.insert(out, #timers .. " " .. notes[#notes])
vim.fn.writefile(out, vim.env.OUT)
vim.cmd("qa!")
LUA

cd "$work/project" || exit 1
XDG_STATE_HOME="$work/state" OUT="$work/out" timeout 60 env -u TMUX nvim --headless -c "luafile $work/t.lua" >/dev/null 2>&1
mapfile -t got <"$work/out" 2>/dev/null
source "$repo/tests/lib.sh"
check "19:01" "${got[0]:-}" 'resets 7pm: "continue" is announced for 19:01'
check "true" "${got[1]:-}" 'and the timer is set for then'
check "continue" "${got[2]:-}" '"continue" is sent when the timer fires'
check "1" "${got[3]:-}" 'writing in the chat first cancels it'
check "07:31" "${got[4]:-}" 'resets 7:30am is read'
check '0 OpenCode hit its usage limit; send "continue" when it resets' "${got[5]:-}" 'a reset with a date is not guessed at'

[ "$fails" = 0 ] && echo "ok: codecompanion limit"
exit "$fails"
