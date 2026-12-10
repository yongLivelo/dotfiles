// Desktop alert through `agent-notify`, like the Claude, agy and Codex hooks: "Turn finished" (or
// "Failed") when a turn of a session started in this TUI ends, "Needs your input" when it asks for
// a permission or an answer. No alert for a turn you interrupted. All TUIs share one background
// server and see every session's events, so only sessions whose turn started while shown in this
// TUI count; their subagents' questions count too. Inside Neovim (`opencode acp`) no TUI runs, and
// Neovim sends the alerts itself.
import { spawn } from 'node:child_process';
import { Plugin } from '@opencode/plugin/tui';

function notify(message: string, dir: string | undefined) {
  // label with the session's folder: a TUI also opens sessions started in other worktrees of its project
  const child = spawn('agent-notify', ['OpenCode', message, dir ?? process.cwd()], { stdio: 'ignore', detached: true });
  child.on('error', () => {}); // agent-notify missing: no alert, never a crash
  child.unref();
}

export default Plugin.define({
  id: 'agent-notify',
  setup(ctx) {
    const mine = new Set<string>(); // root sessions whose turns this TUI started

    function shownRoot(): string | undefined {
      const route = ctx.ui.router.current();
      return route.type === 'session' ? ctx.data.session.root(route.sessionID) : undefined;
    }

    // any throw (an API change) falls back to the TUI's folder: a label must never stop an alert
    const folder = (sessionID: string): string | undefined => {
      try {
        return ctx.data.session.get(ctx.data.session.root(sessionID))?.location?.directory;
      } catch {
        return undefined;
      }
    };

    return ctx.data.listen(({ details: event }) => {
      switch (event.type) {
        case 'session.execution.started': {
          const root = ctx.data.session.root(event.data.sessionID);
          // a turn started in another TUI makes that one the owner, so only one TUI alerts
          if (root === event.data.sessionID) {
            if (root === shownRoot()) mine.add(root);
            else mine.delete(root);
          }
          return;
        }
        case 'session.execution.succeeded':
        case 'session.execution.failed':
          if (mine.has(event.data.sessionID)) {
            notify(event.type === 'session.execution.failed' ? 'Failed' : 'Turn finished', folder(event.data.sessionID));
          }
          return;
        case 'permission.asked':
          if (mine.has(ctx.data.session.root(event.data.sessionID))) notify('Needs your input', folder(event.data.sessionID));
          return;
        case 'form.created':
          if (mine.has(ctx.data.session.root(event.data.form.sessionID))) notify('Needs your input', folder(event.data.form.sessionID));
          return;
        case 'session.deleted':
          mine.delete(event.data.sessionID);
          return;
      }
    });
  },
});
