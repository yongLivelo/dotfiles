#!/usr/bin/env bash
# Open a pane's full scrollback in Neovim inside a tmux popup (bound to `C-a E`).
# A normal buffer, not a terminal buffer: long lines stay whole so search and yank work,
# baleia.nvim turns the captured ANSI colors into highlights, and the cursor starts on the
# last real line. `q` closes the popup.
set -euo pipefail

pane=${1:?usage: scrollback.sh PANE_ID}
f=$(mktemp "${TMPDIR:-/tmp}/tmux-scrollback.XXXXXX")

# -e keeps colors, -J joins wrapped lines; awk drops the blank rows below the prompt but keeps
# inner blank lines as they were. A row of styled spaces is only color codes, so blank too.
if ! tmux capture-pane -p -e -J -S - -E - -t "$pane" |
  awk '{ s = $0; gsub(/\033\[[0-9;:]*m/, "", s) }
    s ~ /[^ \t]/ { printf "%s", held; held = ""; print; next } { held = held $0 "\n" }' >"$f"; then
  rm -f "$f"
  exit 1
fi

# The popup's shell deletes the file once Neovim exits (display-popup may return before that).
tmux display-popup -E -T " Scrollback " -w 90% -h 90% \
  "nvim -n -c 'setlocal buftype=nofile nonumber norelativenumber signcolumn=no' -c 'lua require(\"baleia\").setup({}).once(0)' -c 'nnoremap <buffer> q <cmd>qa!<cr>' + '$f'; rm -f '$f'"
