#!/usr/bin/env bash
read -rp "New worktree branch name: " branch
[[ -n "$branch" ]] && workmux add "$branch"
