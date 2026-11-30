#!/usr/bin/env bash
read -rp "Branch name: " branch
read -rp "Initial prompt: " prompt
[[ -n "$branch" ]] && workmux add "$branch" --prompt "$prompt"
