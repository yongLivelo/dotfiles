-- CodeCompanion chats with ACP agents (OpenCode, Claude Code, Antigravity, Codex) through my
-- codecompanion-agents.nvim: its lazy.lua brings CodeCompanion, the <leader>a keys, the four agents
-- and the blink/lualine/render-markdown bits (its README is the guide). Only my own setup is here.
return {
  {
    "yongLivelo/codecompanion-agents.nvim",
    opts = {
      -- Silence the agents' own `agent-notify` hooks: Neovim sends the alerts for its chats itself.
      -- Their workmux status hooks are silenced by agent-bin/workmux first on PATH, so the hooks can
      -- stay exactly as `workmux setup` writes them (it asks again on every `workmux add` otherwise).
      agent_env = {
        AGENT_NOTIFY = function()
          return "off"
        end,
        PATH = function()
          return vim.fn.stdpath("config") .. "/agent-bin:" .. vim.env.PATH
        end,
      },
    },
  },
}
