# Global rules (every agent: Claude Code, OpenCode, agy, Codex)

## Git

- Never commit unless I ask for it in this conversation: no `git commit`, `--amend`, rebase, merge, cherry-pick, revert, or anything else that creates or rewrites commits. Running `/push` (Codex: `$push`) counts as asking.
- Never push unless I ask.
- No AI attribution in commits or pull requests: no `Co-Authored-By` trailer for any agent or model, and no "Generated with" line. Commits are mine alone.
- A request to commit covers that commit only, not later work: after it, go back to leaving changes uncommitted.
- When the work is done, leave the changes uncommitted and say they are ready to review. This holds even when a repo's own instructions say to commit after each step.

## Checking your work

- Before saying something works, run it the way I will use it (a real terminal, the real app, a copy of my real state), not only unit or headless tests: those have missed hangs and keys that did nothing for me.
- Say plainly what you checked and what you didn't.

## Parallel work

- I run one agent per task. Work that should run alongside another agent's goes in its own git worktree (workmux: `prefix+w` → add), never in the same folder as another agent.
