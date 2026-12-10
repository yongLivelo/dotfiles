#!/bin/bash
# agent-notify labels the alert with the folder's name, also when the folder ends in a slash.
set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/agent-notify-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

# a notify-send shim records the alert's body (notify-send -a APP TITLE BODY)
# shellcheck disable=SC2016 # $4 is for the shim, not this shell
printf '#!/bin/sh\nprintf "%%s\\n" "$4" >"%s/body"\n' "$work" >"$work/notify-send"
chmod +x "$work/notify-send"
run() { PATH="$work:$PATH" AGENT_NOTIFY='' "$repo/.local/bin/agent-notify" Codex 'Turn finished' "$1"; cat "$work/body"; }

check 'Turn finished · proj' "$(run /home/x/proj)" 'folder name in the label'
check 'Turn finished · proj' "$(run /home/x/proj/)" 'trailing slash keeps the folder name'

[ "$fails" = 0 ] && echo "ok: agent-notify"
exit "$fails"
