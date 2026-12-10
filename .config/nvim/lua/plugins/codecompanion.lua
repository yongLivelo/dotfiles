-- CodeCompanion chats with ACP agents (OpenCode, Claude Code, Antigravity, Codex) through my
-- codecompanion-agents.nvim: its lazy.lua brings CodeCompanion, the <leader>a keys, the four agents
-- and the blink/lualine/render-markdown bits (its README is the guide). Only my own setup is here.
return {
  {
    "yongLivelo/codecompanion-agents.nvim",
    opts = {
      -- Silence the agents' own `agent-notify` hooks: Neovim sends the alerts for its chats itself.
      -- (Their workmux status hooks are muted by the plugin: it puts its own workmux shim first on
      -- their PATH.)
      agent_env = {
        AGENT_NOTIFY = function()
          return "off"
        end,
      },
    },
  },
}
