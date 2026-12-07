-- CodeCompanion: chat with ACP agents (OpenCode, Claude Code, Antigravity, Codex) in a Vim buffer.
-- Each agent keeps its own sessions, so `<leader>as` (or `/resume` in a fresh chat) lists sessions
-- started in the standalone TUIs too.
local agents = {
  { name = "opencode", label = "OpenCode" },
  { name = "claude_code", label = "Claude Code" },
  { name = "agy", label = "Antigravity (agy)" },
  { name = "codex", label = "Codex" },
}

local function pick_agent(on_pick)
  vim.ui.select(agents, {
    prompt = "Agent",
    format_item = function(agent)
      return agent.label
    end,
  }, function(agent)
    if agent then
      on_pick(agent.name)
    end
  end)
end

local function new_chat_with_agent()
  pick_agent(function(name)
    vim.cmd("CodeCompanionChat adapter=" .. name)
  end)
end

local function open_chats()
  if not package.loaded["codecompanion"] then
    return {}
  end
  return vim.tbl_map(function(entry)
    return entry.chat
  end, require("codecompanion.interactions.chat").buf_get_chat())
end

local function can_delete(conn)
  local caps = conn._agent_info and conn._agent_info.agentCapabilities
  local session_caps = caps and caps.sessionCapabilities
  return type(session_caps) == "table" and type(session_caps.delete) == "table"
end

local function format_session(s)
  local when = s.updatedAt and s.updatedAt:gsub("T", " "):sub(1, 16) or "?"
  return when .. "  " .. (s.title or s.sessionId)
end

-- CodeCompanion's own `/resume`, so a resumed chat is rendered exactly as it would be
local function run_resume(chat)
  require("codecompanion.interactions.chat.slash_commands.builtin.resume")
    .new({ Chat = chat, config = require("codecompanion.config").interactions.chat.slash_commands.resume })
    :execute()
end

-- An open, connected chat for this agent; with `unused`, only one with no message yet (e.g. the
-- one sesh opens), since `/resume` is only allowed before the first message.
local function find_chat(name, unused)
  for _, chat in ipairs(open_chats()) do
    local conn = chat.acp_connection
    local used = vim.iter(chat.messages or {}):any(function(m)
      return m.role == "user" and m.content ~= ""
    end)
    if chat.adapter.name == name and conn and conn:is_ready() and conn.session_id and not (unused and used) then
      return chat
    end
  end
end

-- Open a chat for this agent and call on_ready(chat) once its session exists. `/resume` typed
-- before that falls back to CodeCompanion's own, empty, saved sessions. ACPConnected carries the
-- chat's buffer; ACPSessionPost (no buffer) follows when its session is created.
local function open_chat_then(name, on_ready)
  local group = vim.api.nvim_create_augroup("codecompanion_resume", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "CodeCompanionACPConnected",
    once = true,
    callback = function(connected)
      vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "CodeCompanionACPSessionPost",
        once = true,
        callback = function()
          vim.schedule(function()
            local chat = require("codecompanion").buf_get_chat(connected.data.bufnr)
            if chat then
              on_ready(chat)
            end
          end)
        end,
      })
    end,
  })
  vim.cmd("CodeCompanionChat adapter=" .. name)
end

-- Load an already chosen session through `/resume`: its list is narrowed to that session (see
-- session_list below) and its picker answered once.
local function resume_chosen(chat, session)
  chat.acp_connection._resume_only = session
  local select = vim.ui.select
  vim.ui.select = function(items, opts, on_choice)
    vim.ui.select = select
    if opts and opts.prompt == "Resume Session" then
      return on_choice(items[1], 1)
    end
    return select(items, opts, on_choice)
  end
  run_resume(chat)
end

-- Sessions listed are those of the current :pwd. Fastest path first:
--   1. an unused chat for the agent: resume right in it
--   2. a used chat for the agent: list through its connection at once, then open a new chat for
--      the chosen session (a used chat can't resume)
--   3. no chat for the agent: a new chat has to connect before anything can be listed
local function resume_session()
  pick_agent(function(name)
    local unused = find_chat(name, true)
    if unused then
      if not unused.ui:is_visible() then
        unused.ui:open()
      end
      return run_resume(unused)
    end
    local any = find_chat(name, false)
    if not any then
      return open_chat_then(name, run_resume)
    end
    require("codecompanion.utils.async").sync(function()
      local sessions = any.acp_connection:session_list()
      vim.schedule(function()
        if #sessions == 0 then
          return vim.notify("No other sessions for " .. vim.fn.getcwd(), vim.log.levels.INFO)
        end
        vim.ui.select(sessions, { prompt = "Resume session", format_item = format_session }, function(s)
          if s then
            vim.notify("Opening " .. format_session(s) .. "…")
            open_chat_then(name, function(chat)
              resume_chosen(chat, s)
            end)
          end
        end)
      end)
    end)()
  end)
end

-- Delete one of the current chat agent's sessions (for the current :pwd).
local function delete_session()
  local chat = require("codecompanion").last_chat()
  local conn = chat and chat.acp_connection
  if not (conn and conn:is_ready()) then
    return vim.notify("Open a chat with the agent first (<leader>ah)", vim.log.levels.WARN)
  end
  if not can_delete(conn) then
    return vim.notify(conn.adapter.formatted_name .. " can't delete sessions", vim.log.levels.WARN)
  end
  require("codecompanion.utils.async").sync(function()
    local sessions = conn:session_list()
    vim.schedule(function()
      if #sessions == 0 then
        return vim.notify("No sessions for " .. vim.fn.getcwd(), vim.log.levels.INFO)
      end
      vim.ui.select(sessions, { prompt = "Delete session", format_item = format_session }, function(s)
        if not s then
          return
        end
        if s.sessionId == conn.session_id then
          return vim.notify("That session is open in this chat", vim.log.levels.WARN)
        end
        if vim.fn.confirm("Delete " .. format_session(s) .. "?", "&Yes\n&No", 2) == 1 then
          conn:send_rpc_request({ method = "session/delete", params = { sessionId = s.sessionId } })
          vim.notify("Deleted " .. format_session(s))
        end
      end)
    end)
  end)()
end

-- Every chat creates an empty session as soon as it connects (the agent drops it again when the chat
-- closes). Hide sessions that are open in any chat from the pickers, and when `/resume` (only allowed
-- before the first message) loads another session, delete the chat's empty one, so resuming just switches.
local function drop_empty_session_on_resume()
  local Connection = require("codecompanion.acp")
  local session_list = Connection.session_list
  function Connection:session_list(opts)
    if self._resume_only then
      local only = self._resume_only
      self._resume_only = nil
      return { only }
    end
    local open = { [self.session_id or ""] = true }
    for _, chat in ipairs(open_chats()) do
      if chat.acp_connection and chat.acp_connection.session_id then
        open[chat.acp_connection.session_id] = true
      end
    end
    return vim.tbl_filter(function(s)
      return not open[s.sessionId]
    end, session_list(self, opts))
  end
  local load_session = Connection.load_session
  function Connection:load_session(session_id, opts)
    local empty = self.session_id
    local ok = load_session(self, session_id, opts)
    if ok and empty and empty ~= session_id and can_delete(self) then
      self:send_rpc_request({ method = "session/delete", params = { sessionId = empty } })
    end
    return ok
  end
end

-- Spinner notification while an agent works on a prompt (from <C-s> until the reply ends).
local function show_progress()
  local frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
  local timers = {}
  local function name(data)
    return data.adapter and data.adapter.formatted_name or "Agent"
  end
  vim.api.nvim_create_autocmd("User", {
    pattern = "CodeCompanionRequestStarted",
    callback = function(ev)
      local data = ev.data or {}
      if not data.id then
        return
      end
      local frame, timer = 0, assert(vim.uv.new_timer())
      timers[data.id] = timer
      timer:start(
        0,
        120,
        vim.schedule_wrap(function()
          if timers[data.id] ~= timer then
            return
          end
          frame = frame % #frames + 1
          vim.notify(name(data) .. " is working…", vim.log.levels.INFO, {
            id = "codecompanion_" .. data.id,
            title = "CodeCompanion",
            icon = frames[frame],
            timeout = false,
          })
        end)
      )
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    pattern = "CodeCompanionRequestFinished",
    callback = function(ev)
      local data = ev.data or {}
      local timer = data.id and timers[data.id]
      if not timer then
        return
      end
      timers[data.id] = nil
      timer:stop()
      timer:close()
      local failed = data.status == "error"
      vim.notify(
        name(data) .. (data.status == "cancelled" and " cancelled" or failed and " failed" or " done"),
        failed and vim.log.levels.ERROR or vim.log.levels.INFO,
        { id = "codecompanion_" .. data.id, title = "CodeCompanion", icon = failed and "✗" or "✓", timeout = 2000 }
      )
    end,
  })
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
      { "<leader>as", resume_session, desc = "Resume AI session…" },
      { "<leader>ad", delete_session, desc = "Delete AI session…" },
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
    config = function(_, opts)
      require("codecompanion").setup(opts)
      drop_empty_session_on_resume()
    end,
    init = function()
      show_progress()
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
