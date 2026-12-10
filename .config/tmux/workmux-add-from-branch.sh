#!/usr/bin/env bash
# Open a worktree for an existing local or remote branch (workmux checks it out, it does not branch off it)
branch=$(git for-each-ref --format='%(refname:short)' --exclude='refs/remotes/*/HEAD' refs/heads refs/remotes |
  fzf --reverse --prompt="Branch > ")
[[ -z "$branch" ]] || workmux add "$branch"
