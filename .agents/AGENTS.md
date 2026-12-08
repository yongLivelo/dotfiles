# Global rules (every agent: Claude Code, OpenCode, agy, Codex)

## Git

- Never commit unless I ask for it in this conversation: no `git commit`, `--amend`, rebase, merge, cherry-pick, revert, or anything else that creates or rewrites commits. Running `/push` (Codex: `$push`) counts as asking.
- Never push unless I ask.
- A request to commit covers that commit only, not later work: after it, go back to leaving changes uncommitted.
- When the work is done, leave the changes uncommitted and say they are ready to review. This holds even when a repo's own instructions say to commit after each step.
