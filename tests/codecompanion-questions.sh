#!/bin/bash

# CodeCompanion question popups (ACP elicitation/create, answered in
# .config/nvim/lua/plugins/codecompanion.lua): a Claude-style form goes through
# the real patched request handler with scripted popups. Checks field order
# (question_2 before question_10), a non-number being asked again, multi-select,
# "Type my own answer" landing in the <key>_custom field, cancel, and every field
# skipped sending an empty object (not []).
# Needs the Neovim config with CodeCompanion installed.
# usage: tests/codecompanion-questions.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/cc-questions-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/project" "$work/state"

cat >"$work/t.lua" <<'LUA'
require("codecompanion") -- loads the plugin and its patches
local Connection = require("codecompanion.acp")
local out = {}
local function run(answers, schema)
  local sent, asked = nil, {}
  local conn = setmetatable({
    adapter = { formatted_name = "Claude Code" },
    send_result = function(_, _, result) sent = result end,
  }, { __index = Connection })
  local function next_answer(prompt)
    table.insert(asked, prompt)
    return table.remove(answers, 1)
  end
  vim.ui.select = function(items, opts, cb)
    local want = next_answer(opts.prompt)
    for i, item in ipairs(items) do
      if want and opts.format_item(item):find(want, 1, true) then
        return cb(item, i)
      end
    end
    cb(nil)
  end
  vim.ui.input = function(opts, cb)
    cb(next_answer(opts.prompt))
  end
  conn:handle_incoming_request_or_notification({
    id = 7,
    method = "elicitation/create",
    params = {
      mode = "form",
      message = "Please answer the following questions.",
      requestedSchema = schema or {
        type = "object",
        required = { "question_2" },
        properties = {
          question_10 = { type = "array", title = "Pick", description = "Which ones?", items = { anyOf = { { const = "A", title = "A" }, { const = "B", title = "B" }, { const = "C", title = "C" } } } },
          question_10_custom = { type = "string", title = "Other" },
          question_0 = { type = "string", title = "Color", description = "Which color?", oneOf = { { const = "Red", title = "Red" }, { const = "Green", title = "Green" } } },
          question_0_custom = { type = "string", title = "Other" },
          question_2 = { type = "integer", description = "How many?" },
        },
      },
    },
  })
  vim.wait(2000, function() return sent ~= nil end, 10)
  return sent, asked
end

local sent, asked = run({ "Green", "three", "3", "[ ] A", "[ ] C", "Done" })
out.order = table.concat(vim.tbl_map(function(p) return p:match("^(%w+)") end, asked), ",")
out.full = vim.json.encode(sent)
sent = run({ "Type my own", "Purple", "3", "Done" })
out.own = vim.json.encode(sent.content)
sent = run({})
out.cancel = sent.action
sent = run({ "" }, { type = "object", properties = { note = { type = "string", description = "Anything else?" } } })
out.empty = sent.action .. " " .. vim.json.encode(sent.content)
vim.fn.writefile({ out.order, out.full, out.own, out.cancel, out.empty }, vim.env.OUT)
vim.cmd("qa!")
LUA

# its own state and folder, and no $TMUX: quitting runs the chat saving (CodeCompanion is loaded),
# which must never touch your saved chats, nor the real workmux window status
cd "$work/project" || exit 1
XDG_STATE_HOME="$work/state" OUT="$work/out" timeout 60 env -u TMUX nvim --headless -c "luafile $work/t.lua" >/dev/null 2>&1
mapfile -t got <"$work/out" 2>/dev/null
source "$repo/tests/lib.sh"
check "Color,How,How,Pick,Pick,Pick" "${got[0]:-}" 'fields asked in natural order, a non-number asked again'
check '{"action":"accept","content":{"question_0":"Green","question_10":["A","C"],"question_2":3}}' \
  "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(json.dumps(d, sort_keys=True, separators=(",", ":")))' "${got[1]:-null}")" 'answers sent back'
check '{"question_0_custom":"Purple","question_10":[],"question_2":3}' \
  "$(python3 -c 'import json,sys; print(json.dumps(json.loads(sys.argv[1]), sort_keys=True, separators=(",", ":")))' "${got[2]:-null}")" 'own answer goes to the _custom field'
check cancel "${got[3]:-}" 'closing a popup cancels'
check "accept {}" "${got[4]:-}" 'every field skipped: content is an empty object'

[ "$fails" = 0 ] && echo "ok: codecompanion questions"
exit "$fails"
