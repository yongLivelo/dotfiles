#!/bin/bash
# tmux/scrollback.sh drops the empty rows below the last line, also rows of styled spaces (only color
# codes once captured), and keeps inner blank rows as they were.
set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/scrollback-test.XXXXXX") || exit 1
sock=scrollback-test-$$
trap 'tmux -L "$sock" kill-server 2>/dev/null; rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

# a private tmux server holds the pane; the shim sends capture-pane there and saves the popup's file
real=$(command -v tmux)
cat >"$work/tmux" <<SH
#!/bin/bash
case \$1 in
  capture-pane) exec "$real" -L "$sock" "\$@" ;;
  display-popup) f=\${!#}; f=\${f##* + \'}; cp "\${f%%\'*}" "$work/shown" ;;
esac
SH
chmod +x "$work/tmux"
"$real" -L "$sock" -f /dev/null new-session -d -x 40 -y 12 \
  "printf 'one\n\n\033[1mtwo\033[0m\n\033[1m   \033[0m\n\033[31m  \033[0m\n'; sleep 30"
sleep 0.5
PATH="$work:$PATH" TMPDIR=$work bash "$repo/.config/tmux/scrollback.sh" %0
check $'one\n\n\e[1mtwo' "$(cat -- "$work/shown" 2>&1)" 'trailing blank and styled-space rows dropped'

[ "$fails" = 0 ] && echo "ok: scrollback"
exit "$fails"
