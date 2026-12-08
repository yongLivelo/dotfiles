#!/bin/bash

# CodeCompanion alerts (alert() and show_progress in .config/nvim/lua/plugins/codecompanion.lua):
# fake `workmux` and `agent-notify` first on PATH log their arguments while headless Neovim fires
# the request events. Checks register-agent once, "done" held back while another request still
# runs, a desktop alert only while Neovim is unfocused, none for a cancelled turn, and the
# working toast following a tab change (zoom).
# Needs the Neovim config with CodeCompanion installed.
# usage: tests/codecompanion-alerts.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/cc-alerts-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/bin" "$work/project"
for tool in workmux agent-notify; do
  printf '#!/bin/sh\necho "$*" >>"%s/%s.log"\n' "$work" "$tool" >"$work/bin/$tool"
  chmod +x "$work/bin/$tool"
done

cat >"$work/t.lua" <<'LUA'
vim.notify = function() end
local log = vim.env.WORK .. "/workmux.log"
local function fire(event, data)
  local before = #(vim.uv.fs_stat(log) and vim.fn.readfile(log) or {})
  data.adapter = { formatted_name = "OpenCode" }
  vim.api.nvim_exec_autocmds("User", { pattern = "CodeCompanionRequest" .. event, data = data })
  -- one status call per event (two for the first: register-agent too); wait so the log stays in order
  vim.wait(3000, function()
    return #(vim.uv.fs_stat(log) and vim.fn.readfile(log) or {}) > before + (before == 0 and 1 or 0)
  end)
end
fire("Started", { id = 1 })
fire("Started", { id = 2 })
fire("Finished", { id = 1, status = "success" }) -- focused, and request 2 still runs
vim.api.nvim_exec_autocmds("FocusLost", {})
fire("Finished", { id = 2, status = "success" })
fire("Started", { id = 3 })
fire("Finished", { id = 3, status = "cancelled" })
vim.wait(500)
-- the spinner toast follows a tab change (zoom): its float must be in the new tab
vim.notify = Snacks.notifier.notify
vim.api.nvim_exec_autocmds("User", { pattern = "CodeCompanionRequestStarted", data = { id = 4 } })
vim.wait(300)
vim.cmd("tabnew")
local toast = false
vim.wait(1000, function()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    toast = toast or vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "snacks_notif"
  end
  return toast
end)
vim.fn.writefile({ tostring(toast) }, vim.env.WORK .. "/toast")
vim.cmd("qa!")
LUA

cd "$work/project" || exit 1
WORK="$work" TMUX=/tmp/fake,1,0 PATH="$work/bin:$PATH" timeout 60 nvim --headless -c "luafile $work/t.lua" >/dev/null 2>&1
source "$repo/tests/lib.sh"
check "register-agent|set-window-status working|set-window-status working|set-window-status working|set-window-status done|set-window-status working|set-window-status done|set-window-status working" \
  "$(paste -sd'|' "$work/workmux.log" 2>/dev/null)" 'workmux: registered once, "done" only when no request runs'
check "OpenCode Turn finished $work/project" "$(paste -sd'|' "$work/agent-notify.log" 2>/dev/null)" \
  'one desktop alert: the turn that finished while unfocused, none for the cancelled one'
check "true" "$(cat "$work/toast" 2>/dev/null)" 'the working toast shows in a new tab (zoom)'

[ "$fails" = 0 ] && echo "ok: codecompanion alerts"
exit "$fails"
