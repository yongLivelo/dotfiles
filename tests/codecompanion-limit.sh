#!/bin/bash

# Auto "continue" after a usage limit (continue_after_limit in
# .config/nvim/lua/plugins/codecompanion.lua), in headless Neovim with vim.defer_fn captured: a
# Claude-style "limit · resets 7pm (Asia/Manila)" error schedules "continue" a minute after 19:00,
# checked against the clock a minute at a time (timers pause while the laptop sleeps); writing in the chat first cancels it; "7:30am" is read too,
# and a reset with a date; Codex's "try again at 8:15 PM." (also with a date); agy's quota error, which
# gives no time, retried in 30 min; any other error schedules nothing; a reset across a DST change
# lands on the right hour.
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
local defer, real_time = vim.defer_fn, os.time
vim.defer_fn = function(fn, ms) -- ours step a minute at a time; CodeCompanion sets short ones too
  if ms >= 60000 then table.insert(timers, { fn = fn, ms = ms }) else defer(fn, ms) end
end
local Handler = require("codecompanion.interactions.chat.acp.handler")
local function fail(msg)
  timers = {}
  Handler.new(chat):handle_error(msg)
end
-- 1: scheduled for 19:01; before then a timer only waits again (a sleeping laptop pauses timers,
-- not the clock), at 19:01 it sends "continue"
fail("Internal error: You've hit your 5-hour limit · resets 7pm (Asia/Manila)")
local t = os.date("*t"); t.hour, t.min, t.sec = 19, 1, 0
local target = os.time(t); if target - os.time() <= 60 then target = target + 86400 end
table.insert(out, notes[#notes]:match("goes out at (%d+:%d+)") or notes[#notes])
timers[1].fn() -- a minute later, long before 19:01
table.insert(out, tostring(#timers == 2 and #sent == 0))
os.time = function(tt) return tt and real_time(tt) or target end -- the laptop wakes after 19:01
timers[2].fn()
os.time = real_time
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
-- 4: a reset with a date, three days from now (shown with its date)
local months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local d = os.date("*t", os.time() + 3 * 86400)
fail(("You've hit your weekly limit · resets %s %d, 3am (Asia/Manila)"):format(months[d.month], d.day))
table.insert(out, (notes[#notes]:match("goes out at (.-) unless") or notes[#notes]) .. " " .. ("%02d/%02d"):format(d.month, d.day))
-- 5: Codex, time only and with a date
fail("You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/settings/usage to purchase more credits or try again at 8:15 PM.")
table.insert(out, notes[#notes]:match("goes out at (%d+:%d+)") or notes[#notes])
fail(("You've hit your usage limit. Upgrade to Pro or try again at %s %dth, %d 3:45 PM."):format(months[d.month], d.day, d.year))
table.insert(out, notes[#notes]:match("goes out at %a+ %d+ (%d+:%d+)") or notes[#notes])
-- 6: agy gives no time: tried again in 30 min
local before = os.time()
fail("You have exhausted your quota on this model.")
table.insert(out, tostring(notes[#notes]:match("goes out at (%d+:%d+)") == os.date("%H:%M", before + 1800)) .. " " .. #timers)
-- 7: any other error schedules nothing
local count = #notes
fail("Internal error: connection reset")
local limit_notes = 0
for i = count + 1, #notes do
  limit_notes = limit_notes + (tostring(notes[i]):find("usage limit") and 1 or 0)
end
table.insert(out, #timers .. " " .. limit_notes)
-- 8: a reset across a DST change (the test runs in America/Los_Angeles; DST ends Nov 1, 2026),
-- asked on Oct 31: 7pm on Nov 2 is 19:00 standard time, not 18:00
local oct31 = real_time({ year = 2026, month = 10, day = 31, hour = 12, min = 0, sec = 0 })
os.time = function(tt) return tt and real_time(tt) or oct31 end
fail("You've hit your weekly limit · resets Nov 2, 7pm (America/Los_Angeles)")
os.time = real_time
table.insert(out, notes[#notes]:match("goes out at (.-) unless") or notes[#notes])
vim.fn.writefile(out, vim.env.OUT)
vim.cmd("qa!")
LUA

cd "$work/project" || exit 1
TZ=America/Los_Angeles XDG_STATE_HOME="$work/state" OUT="$work/out" timeout 60 env -u TMUX nvim --headless -c "luafile $work/t.lua" >/dev/null 2>&1
mapfile -t got <"$work/out" 2>/dev/null
source "$repo/tests/lib.sh"
check "19:01" "${got[0]:-}" 'resets 7pm: "continue" is announced for 19:01'
check "true" "${got[1]:-}" 'before then a timer only waits again'
check "continue" "${got[2]:-}" '"continue" is sent when the timer fires'
check "1" "${got[3]:-}" 'writing in the chat first cancels it'
check "07:31" "${got[4]:-}" 'resets 7:30am is read'
want=$(python3 -c 'import datetime as d; t=d.datetime.now()+d.timedelta(days=3); print(t.strftime("%b %d") + " 03:01 " + t.strftime("%m/%d"))')
check "$want" "${got[5]:-}" 'a reset with a date is read, and shown with its date'
check "20:16" "${got[6]:-}" 'Codex: "try again at 8:15 PM." is read'
check "15:46" "${got[7]:-}" 'Codex: "try again at <date> 3:45 PM." is read'
check "true 1" "${got[8]:-}" 'agy: a quota error without a time is tried again in 30 min'
check "0 0" "${got[9]:-}" 'any other error schedules nothing'
check "Nov 02 19:01" "${got[10]:-}" 'a reset across a DST change is read in the right hour'

[ "$fails" = 0 ] && echo "ok: codecompanion limit"
exit "$fails"
