-- CodeCompanion: chat with ACP agents (OpenCode, Claude Code, Antigravity, Codex) in a Vim buffer.
-- Each agent keeps its own sessions, so `/resume` in a chat lists sessions started in the
-- standalone TUIs too (before the first message is sent).
local agents = {
  { name = "opencode", label = "OpenCode" },
  { name = "claude_code", label = "Claude Code" },
  { name = "agy", label = "Antigravity (agy)" },
  { name = "codex", label = "Codex" },
}

local function new_chat_with_agent()
  vim.ui.select(agents, {
    prompt = "Agent",
    format_item = function(agent)
      return agent.label
    end,
  }, function(agent)
    if agent then
      vim.cmd("CodeCompanionChat adapter=" .. agent.name)
    end
  end)
end

return {
  {
    "olimorris/codecompanion.nvim",
    version = "^20",
    dependencies = { "nvim-lua/plenary.nvim", "nvim-treesitter/nvim-treesitter" },
    cmd = { "CodeCompanion", "CodeCompanionChat", "CodeCompanionActions" },
    keys = {
      { "<leader>a", "", desc = "+ai", mode = { "n", "x" } },
      { "<leader>ac", "<cmd>CodeCompanionChat Toggle<cr>", desc = "Toggle AI chat" },
      { "<leader>aa", "<cmd>CodeCompanionChat Add<cr>", mode = "x", desc = "Add selection to AI chat" },
      { "<leader>an", "<cmd>CodeCompanionChat<cr>", desc = "New AI chat" },
      { "<leader>ah", new_chat_with_agent, desc = "New AI chat with agent…" },
      { "<leader>ap", "<cmd>CodeCompanionActions<cr>", mode = { "n", "x" }, desc = "AI action palette" },
    },
    opts = {
      adapters = {
        acp = {
          opts = { show_presets = false },
          opencode = "opencode",
          claude_code = "claude_code", -- `claude-agent-acp` reuses the `claude` login
          codex = function()
            return require("codecompanion.adapters").extend("codex", {
              defaults = { auth_method = "chat-gpt" }, -- the `codex` login; "api-key" uses OPENAI_API_KEY
            })
          end,
          agy = function()
            local helpers = require("codecompanion.adapters.acp.helpers")
            return {
              name = "agy",
              formatted_name = "Antigravity",
              type = "acp",
              roles = { llm = "assistant", user = "user" },
              opts = { vision = true },
              commands = { default = { "agy", "acp" } },
              defaults = { mcpServers = {}, timeout = 20000 },
              parameters = {
                protocolVersion = 1,
                clientCapabilities = { fs = { readTextFile = true, writeTextFile = true } },
                clientInfo = { name = "CodeCompanion.nvim", version = "1.0.0" },
              },
              handlers = {
                lifecycle = {
                  setup = function()
                    return true
                  end,
                  -- agy reuses the `agy` CLI login, so skip ACP's authenticate call
                  auth = function()
                    return true
                  end,
                },
                request = { build_messages = helpers.build_messages },
              },
            }
          end,
        },
        http = { opts = { show_presets = false } },
      },
      interactions = {
        chat = { adapter = "opencode" },
        inline = { adapter = "opencode" },
      },
    },
    init = function()
      -- Agents edit files on disk; reload open buffers (and gitsigns) when a turn finishes.
      vim.api.nvim_create_autocmd("User", {
        pattern = "CodeCompanionChatDone",
        callback = function()
          vim.cmd("silent! checktime")
        end,
      })
    end,
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = { file_types = { "markdown", "codecompanion" } },
  },
}
