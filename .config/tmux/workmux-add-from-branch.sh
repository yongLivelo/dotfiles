#!/usr/bin/env bash
branch=$(git branch -a --format="%(refname:short)" | fzf --reverse --prompt="Base branch > ")
[[ -n "$branch" ]] && workmux add "$branch"
