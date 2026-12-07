---
name: push
description: Stage, commit, and push the current changes. Only when the user asks to push or runs /push.
disable-model-invocation: true
allowed-tools: Bash(git status:*), Bash(git log:*), Bash(git diff:*)
---

# Push

Run `git status --short`, `git diff` and `git log --oneline -5`, group related changes into clean commit(s) matching the repo's recent commit style, run obvious fast checks or linters if present, and push to the remote tracking branch. Stop and warn instead of committing or pushing if secrets, sensitive files, or failing checks show up.
