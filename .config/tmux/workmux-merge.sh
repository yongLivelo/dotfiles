#!/usr/bin/env bash
current=$(git branch --show-current)
read -rp "Merge branch [$current] (Enter to confirm, or type branch): " branch
target="${branch:-$current}"
[[ -z "$target" ]] || workmux merge "$target"
