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

-- A chat counts as used once it has sent a prompt or loaded a session (loaded history is
-- rendered, not stored as messages); an unused chat only holds the empty session it connected with.
local function is_used(chat)
  return (chat.acp_connection and chat.acp_connection._loaded_session)
    or vim.iter(chat.messages or {}):any(function(m)
      return m.role == "user" and m.content ~= ""
    end)
end

-- Every open chat whose agent session exists, by session id
local function chats_by_session()
  local by_session = {}
  for _, chat in ipairs(open_chats()) do
    local conn = chat.acp_connection
    if conn and conn.session_id then
      by_session[conn.session_id] = chat
    end
  end
  return by_session
end

-- Codex is listed once logged in; its ChatGPT auth would otherwise start a browser login
local function agent_available(name)
  return name ~= "codex" or vim.uv.fs_stat(vim.fn.expand("~/.codex/auth.json")) ~= nil
end

-- the agent's own list, before patch_connection() filters it
local function raw_session_list(conn)
  local Connection = require("codecompanion.acp")
  return (Connection._raw_session_list or Connection.session_list)(conn)
end

-- One session-less connection per agent, kept warm for listing sessions and handed to a new chat
-- when one is needed, so switching never waits for an agent to start. Call from a coroutine.
local listers = {}
local function get_lister(name)
  local conn = listers[name]
    or require("codecompanion.acp").new({ adapter = require("codecompanion.adapters").resolve(name) })
  listers[name] = conn
  if conn:connect_and_authenticate() then
    return conn
  end
  if listers[name] == conn then
    listers[name] = nil
  end
end

local function warm_listers()
  for _, agent in ipairs(agents) do
    if agent_available(agent.name) and not listers[agent.name] then
      require("codecompanion.utils.async").sync(function()
        local conn = get_lister(agent.name)
        if conn then
          raw_session_list(conn) -- an agent's first listing reads its store cold; do it now
        end
      end)()
    end
  end
end

-- All agents' sessions for the current :pwd (newest first), skipping the empty session of an
-- unused chat. Waits at most 5 s for a slow agent.
local function collect_sessions(on_done)
  local open = chats_by_session()
  local items, pending, finished = {}, 0, false
  local function finish()
    if finished then
      return
    end
    finished = true
    table.sort(items, function(a, b)
      return (a.session.updatedAt or "") > (b.session.updatedAt or "")
    end)
    vim.schedule(function()
      on_done(items)
    end)
  end
  for _, agent in ipairs(agents) do
    if agent_available(agent.name) then
      pending = pending + 1
      require("codecompanion.utils.async").sync(function()
        local conn = get_lister(agent.name)
        for _, s in ipairs(conn and raw_session_list(conn) or {}) do
          local chat = open[s.sessionId]
          if not chat or is_used(chat) then
            table.insert(items, { agent = agent, session = s, chat = chat })
          end
        end
        pending = pending - 1
        if pending == 0 then
          finish()
        end
      end)()
    end
  end
  if pending == 0 then
    finish()
  end
  vim.defer_fn(finish, 5000)
end

-- Show a chat in the chat pane of this tab, swapping out whichever chat is there (like `}`), or
-- open it if no chat is visible.
local function show_chat(chat)
  local registry = require("codecompanion.interactions.shared.registry")
  local tab = vim.api.nvim_get_current_tabpage()
  for _, other in ipairs(open_chats()) do
    if other.ui:is_visible() and vim.api.nvim_win_get_tabpage(other.ui.winnr) == tab then
      local win = other.ui.winnr
      if other ~= chat then
        registry.get(other.bufnr).hide({ keep_window = true })
        registry.get(chat.bufnr).open({ winnr = win })
      end
      return vim.api.nvim_set_current_win(win)
    end
  end
  registry.get(chat.bufnr).open()
end

-- Load an already chosen session through CodeCompanion's own `/resume`: its list is narrowed to
-- that session (see patch_connection) and its picker answered once.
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

-- A chat to load a session into: an unused connected chat for that agent, else a new hidden chat
-- that takes over the agent's warm lister connection (no new process, no wait).
local function chat_for(agent_name, lister)
  for _, chat in ipairs(open_chats()) do
    local conn = chat.acp_connection
    if chat.adapter.name == agent_name and conn and conn.session_id and not is_used(chat) then
      return chat
    end
  end
  local chat = require("codecompanion.interactions.chat").new({ adapter = agent_name, hidden = true })
  if lister and lister:is_ready() then
    listers[agent_name] = nil
    lister.chat = chat
    chat.acp_connection = lister
    require("codecompanion.interactions.shared.watch").enable()
  end
  return chat
end

-- Open the chosen session in the chat pane: the chat it is already open in, or a chat that loads it.
local function open_session(item)
  if item.chat then
    return show_chat(item.chat)
  end
  local chat = chat_for(item.agent.name, listers[item.agent.name])
  show_chat(chat)
  local function load()
    resume_chosen(chat, item.session)
    warm_listers() -- replace the lister this chat may have taken
  end
  if chat.acp_connection and chat.acp_connection.session_id then
    return load()
  end
  -- a new chat gets its (empty) session right after it is created; load once it exists
  vim.api.nvim_create_autocmd("User", {
    pattern = "CodeCompanionACPSessionPost",
    callback = function()
      if chat.acp_connection and chat.acp_connection.session_id then
        vim.schedule(load)
        return true
      end
    end,
  })
end

-- Pick an agent (with its session count), then one of its sessions; "All agents" lists them together.
local function switch_session()
  collect_sessions(function(items)
    if #items == 0 then
      return vim.notify("No sessions for " .. vim.fn.getcwd(), vim.log.levels.INFO)
    end
    local groups = { { label = "All agents", items = items } }
    for _, agent in ipairs(agents) do
      local mine = vim.tbl_filter(function(item)
        return item.agent == agent
      end, items)
      if #mine > 0 then
        table.insert(groups, { label = agent.label, items = mine, single = true })
      end
    end
    vim.ui.select(groups, {
      prompt = "Agent",
      format_item = function(group)
        return ("%s (%d)"):format(group.label, #group.items)
      end,
    }, function(group)
      if not group then
        return
      end
      vim.ui.select(group.items, {
        prompt = group.label .. " sessions",
        format_item = function(item)
          local agent = group.single and "" or ("%-12s "):format(item.agent.label)
          return agent .. format_session(item.session) .. (item.chat and "  ● open" or "")
        end,
      }, function(item)
        if item then
          open_session(item)
        end
      end)
    end)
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
local function patch_connection()
  local Connection = require("codecompanion.acp")
  local session_list = Connection.session_list
  Connection._raw_session_list = session_list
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
    self._loaded_session = self._loaded_session or ok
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
      { "<leader>as", switch_session, desc = "Switch AI session…" },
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
      patch_connection()
    end,
    init = function()
      show_progress()
      -- Quitting doesn't close chats, so the agent never drops an unused chat's empty session
      -- (closing a chat does); delete those on the way out.
      vim.api.nvim_create_autocmd("VimLeavePre", {
        callback = function()
          for _, chat in ipairs(open_chats()) do
            local conn = chat.acp_connection
            if conn and conn.session_id and conn:is_ready() and not is_used(chat) and can_delete(conn) then
              pcall(conn.send_rpc_request, conn, {
                method = "session/delete",
                params = { sessionId = conn.session_id },
                timeout = 1000,
              })
            end
          end
        end,
      })
      -- start the session listers once the first chat opens, so <leader>as never waits
      vim.api.nvim_create_autocmd("User", {
        pattern = "CodeCompanionChatOpened",
        once = true,
        callback = function()
          vim.schedule(warm_listers)
        end,
      })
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
