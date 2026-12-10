#!/usr/bin/env bash
read -rp "New worktree branch name: " branch
[[ -z "$branch" ]] || workmux add "$branch"
