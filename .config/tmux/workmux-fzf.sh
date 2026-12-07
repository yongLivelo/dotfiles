#!/usr/bin/env bash
action="$1"
# `workmux list` prints a column header first; keep it out of the selectable rows
target=$(workmux list | fzf --reverse --header-lines=1 --prompt="workmux $action > " | awk '{print $1}')
[[ -n "$target" ]] && workmux "$action" "$target"
