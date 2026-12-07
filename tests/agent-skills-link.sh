#!/bin/bash

# agent-skills-link: every shared skill gets linked for Claude and agy, except
# code-review for Claude; existing entries are left alone; links to removed shared
# skills are cleaned up but unrelated broken links are not; a second run changes
# nothing. Runs against a throwaway $HOME.
# usage: tests/agent-skills-link.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/agent-skills-link-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

export HOME=$work
src=$HOME/.agents/skills
claude=$HOME/.claude/skills
agy=$HOME/.gemini/config/skills
mkdir -p "$src/tdd" "$src/code-review" "$claude/keep"
echo mine >"$claude/keep/SKILL.md"
ln -s "$src/gone" "$claude/gone"         # shared skill that was removed
ln -s /nonexistent/elsewhere "$claude/other" # someone else's broken link

"$repo/.local/bin/agent-skills-link"
check "$src/tdd" "$(readlink "$claude/tdd")" 'skill linked for Claude'
check "$src/tdd" "$(readlink "$agy/tdd")" 'skill linked for agy'
check no "$(present "$claude/code-review")" 'code-review not linked for Claude'
check "$src/code-review" "$(readlink "$agy/code-review")" 'code-review linked for agy'
check mine "$(cat "$claude/keep/SKILL.md")" 'existing entry left alone'
check no "$(present "$claude/gone")" 'link to a removed shared skill cleaned up'
check yes "$(present "$claude/other")" 'unrelated broken link kept'

before=$(ls -l "$claude" "$agy")
"$repo/.local/bin/agent-skills-link"
check "$before" "$(ls -l "$claude" "$agy")" 'second run changes nothing'

[ "$fails" = 0 ] && echo "ok: agent-skills-link"
exit "$fails"
