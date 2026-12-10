#!/bin/bash
# shellcheck disable=SC2016 # the stubs written below expand their own variables when they run

# The tmux workmux menu (prefix+w): its popups that run .config/tmux/workmux-*.sh stay open when
# workmux fails (display-popup -EE), so its error (a merge conflict, a branch that exists) is not
# lost when the popup closes; and each script exits 0 when you cancel (empty input, Esc in fzf),
# so cancelling still closes the popup, and non-zero when workmux fails.
# usage: tests/workmux-popups.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/workmux-popups-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

grep -n 'workmux-[a-z-]*\.sh' "$repo/.tmux.conf" | grep -v -- ' -EE ' | while IFS= read -r line; do
  echo "FAIL: .tmux.conf popup closes on a workmux error (needs -EE): ${line%%:*}"
done | grep . && fails=$((fails + 1))

# stubs: workmux exits with $WM_RC and logs its call; fzf picks $FZF_PICK (none: Esc, 130);
# git and workmux list print one row
mkdir -p "$work/bin"
printf '#!/bin/sh\n[ "$1" = list ] && { echo "NAME"; echo "feat x"; exit 0; }\necho "$*" >>"%s/log"\nexit "${WM_RC:-0}"\n' "$work" >"$work/bin/workmux"
printf '#!/bin/sh\ncat >/dev/null\n[ -n "${FZF_PICK-}" ] || exit 130\necho "$FZF_PICK"\n' >"$work/bin/fzf"
printf '#!/bin/sh\necho main\n' >"$work/bin/git"
chmod +x "$work/bin/"*
t=$repo/.config/tmux
run() { # <input> <script> [args]: prints exit code
  local input=$1
  shift
  : >"$work/log"
  printf '%s' "$input" | PATH="$work/bin:/usr/bin:/bin" bash "$@" >/dev/null 2>&1
  echo $?
}

check 0 "$(run '' "$t/workmux-add-branch.sh")" 'add: empty name exits 0'
check "" "$(cat "$work/log")" 'add: empty name runs nothing'
check 0 "$(run $'b1\n' "$t/workmux-add-branch.sh")" 'add: success exits 0'
check "add b1" "$(cat "$work/log")" 'add: runs workmux add'
check 1 "$(WM_RC=1 run $'b1\n' "$t/workmux-add-branch.sh")" 'add: workmux failure exits non-zero'
check 0 "$(run '' "$t/workmux-add-from-branch.sh")" 'add from branch: Esc exits 0'
check 1 "$(FZF_PICK=main WM_RC=1 run '' "$t/workmux-add-from-branch.sh")" 'add from branch: failure exits non-zero'
check 0 "$(run '' "$t/workmux-fzf.sh" remove)" 'fzf picker: Esc exits 0'
check "" "$(cat "$work/log")" 'fzf picker: Esc runs nothing'
check 1 "$(FZF_PICK='feat x' WM_RC=1 run '' "$t/workmux-fzf.sh" merge)" 'fzf picker: failure exits non-zero'
check "merge feat" "$(cat "$work/log")" 'fzf picker: runs the picked worktree'
check 1 "$(WM_RC=1 run $'\n' "$t/workmux-merge.sh")" 'merge: failure exits non-zero'
check "merge main" "$(cat "$work/log")" 'merge: Enter merges the current branch'

[ "$fails" = 0 ] && echo "ok: workmux popups"
exit "$fails"
