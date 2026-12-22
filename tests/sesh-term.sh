#!/bin/bash
# shellcheck disable=SC2016 # the stub written below expands its own variables when it runs

# The sesh picker's Ctrl-D, in the real picker (fish, fzf) on a private tmux server: on a session
# that isn't running it closes nothing, not even one whose name only starts the same way
# (dotfiles -> dotfiles/loop), and on a running one, spaces in its name included, it closes that one.
# usage: tests/sesh-term.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
for tool in tmux fzf fish; do
  command -v "$tool" >/dev/null || {
    echo "skip: $tool not installed"
    exit 0
  }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/sesh-term-test.XXXXXX") || exit 1
# never the real tmux server: its own socket folder, no $TMUX, no user config
unset TMUX TMUX_PANE FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE
export TMUX_TMPDIR=$work HOME=$work XDG_CONFIG_HOME=$work XDG_DATA_HOME=$work XDG_STATE_HOME=$work XDG_CACHE_HOME=$work
trap 'tmux kill-server 2>/dev/null; rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

mkdir "$work/bin"
printf '#!/bin/sh\n[ "$1" = list ] || exit 0\necho list >>"%s/log"\necho "* $PICK"\n' "$work" >"$work/bin/sesh"
chmod +x "$work/bin/sesh"
tmux -f /dev/null new-session -d -s keep 'sleep 60'

ctrl_d() { # <listed session>: presses Ctrl-D on it in the picker, prints the sessions left
  : >"$work/log"
  tmux new-session -d -s picker -x 120 -y 30 \
    env "PICK=$1" "PATH=$work/bin:$PATH" "$repo/.local/bin/sesh-term" # tmux -e can't set PATH
  wait_for "tmux capture-pane -p -t =picker: | grep -qF '* $1'" || return # nothing printed: the check fails
  tmux send-keys -t =picker: C-d
  wait_for "[ \"\$(wc -l <'$work/log')\" -ge 2 ]" || return # the reload that follows the kill
  tmux kill-session -t =picker
  tmux list-sessions -F '#S' | paste -sd,
}
wait_for() { # <command>: retries it for up to 5 s
  for _ in {1..50}; do
    eval "$1" && return
    sleep 0.1
  done
  echo "FAIL: timed out: $1" >&2
  return 1
}

tmux new-session -d -s dotfiles/loop 'sleep 60'
tmux new-session -d -s 'my notes' 'sleep 60'
check 'dotfiles/loop,keep,my notes' "$(ctrl_d dotfiles)" 'Ctrl-D on a session that is not running closes nothing'
check 'dotfiles/loop,keep' "$(ctrl_d 'my notes')" 'Ctrl-D closes the running session under the cursor'

[ "$fails" = 0 ] && echo "ok: sesh-term"
exit "$fails"
