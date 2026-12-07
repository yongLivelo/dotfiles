#!/usr/bin/env bash
# Open a pane's full scrollback in Neovim inside a tmux popup (bound to `C-a E`).
# Plain text, not a terminal buffer: long lines stay whole so search and yank work,
# and the cursor starts on the last real line. `q` closes the popup.
set -euo pipefail

pane=${1:?usage: scrollback.sh PANE_ID}
f=$(mktemp "${TMPDIR:-/tmp}/tmux-scrollback.XXXXXX")

# -J joins wrapped lines; awk drops the blank rows below the prompt but keeps inner blank lines.
if ! tmux capture-pane -p -J -S - -E - -t "$pane" |
  awk 'NF { for (; blank > 0; blank--) print ""; print; next } { blank++ }' >"$f"; then
  rm -f "$f"
  exit 1
fi

# The popup's shell deletes the file once Neovim exits (display-popup may return before that).
tmux display-popup -E -T " Scrollback " -w 90% -h 90% \
  "nvim -R -n -c 'setlocal nomodifiable nonumber norelativenumber signcolumn=no' -c 'nnoremap <buffer> q <cmd>qa!<cr>' + '$f'; rm -f '$f'"
