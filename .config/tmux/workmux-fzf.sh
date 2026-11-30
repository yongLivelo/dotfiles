#!/usr/bin/env bash
action="$1"
target=$(workmux list | fzf --reverse --prompt="workmux $action > " | awk "{print \$1}")
[[ -n "$target" ]] && workmux "$action" "$target"
