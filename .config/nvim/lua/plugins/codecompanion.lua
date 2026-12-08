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

-- Advertise form/url elicitation so agents ask their multiple-choice questions through
-- answer_elicitation() (Claude even disables AskUserQuestion without it), and silence the agent's
-- own `agent-notify` hooks: Neovim sends the alerts for its chats itself (see alert()).
local function for_nvim(adapter)
  adapter.parameters.clientCapabilities.elicitation = { form = vim.empty_dict(), url = vim.empty_dict() }
  adapter.env = vim.tbl_extend("force", adapter.env or {}, {
    AGENT_NOTIFY = function()
      return "off"
    end,
  })
  return adapter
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

-- Alerts for chats in Neovim (their agents run with AGENT_NOTIFY=off, see for_nvim): a desktop
-- notification through `agent-notify` while Neovim is unfocused (as OpenCode's TUI does), and the
-- workmux status of this tmux window (working / waiting / done) for its sidebar and dashboard.
local focused, busy, registered = true, {}, false
local function alert(agent, message, status)
  if vim.env.TMUX and vim.fn.executable("workmux") == 1 then
    local cmd = { "workmux", "set-window-status", next(busy) and status == "done" and "working" or status }
    if registered then
      vim.system(cmd)
    else
      registered = true
      vim.system({ "workmux", "register-agent" }, {}, function()
        vim.system(cmd)
      end)
    end
  end
  if message and not focused and vim.fn.executable("agent-notify") == 1 then
    vim.system({ "agent-notify", agent, message, vim.fn.getcwd() })
  end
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

-- The chat shown in this tab, else the last one used
local function current_chat()
  local tab = vim.api.nvim_get_current_tabpage()
  for _, chat in ipairs(open_chats()) do
    if chat.ui:is_visible() and vim.api.nvim_win_get_tabpage(chat.ui.winnr) == tab then
      return chat
    end
  end
  return package.loaded["codecompanion"] and require("codecompanion").last_chat() or nil
end

-- Agent bar: with two or more chats open, a bar on the chat window lists them (oldest first), the
-- shown one highlighted and ● on those still working; <C-^> in a chat flips to the previous one.
function _G.codecompanion_agent_bar()
  local shown = vim.api.nvim_win_get_buf(vim.g.statusline_winid or 0)
  local chats = open_chats()
  table.sort(chats, function(a, b)
    return a.bufnr < b.bufnr
  end)
  local parts = {}
  for _, chat in ipairs(chats) do
    local title = chat.title and (" · " .. vim.fn.strcharpart(chat.title, 0, 18)) or ""
    local item = (" %s%s%s "):format(
      chat.adapter.formatted_name,
      title,
      (chat.current_request or chat._turn_in_progress) and " ●" or ""
    )
    table.insert(parts, (chat.bufnr == shown and "%#TabLineSel#" or "%#TabLine#") .. item:gsub("%%", "%%%%"))
  end
  return table.concat(parts) .. "%#TabLineFill#"
end

local chat_mru = {} -- chat buffers, most recently shown first

local function flip_chat()
  local current = current_chat()
  local open = {}
  for _, chat in ipairs(open_chats()) do
    open[chat.bufnr] = chat
  end
  for _, bufnr in ipairs(chat_mru) do
    if open[bufnr] and open[bufnr] ~= current then
      return show_chat(open[bufnr])
    end
  end
  vim.notify("No other AI chat", vim.log.levels.WARN)
end

-- The bar goes on every chat window while two or more chats are open and comes off otherwise
-- (an empty winbar option still takes a line, so set the option itself). Chat windows also feed
-- the MRU list. (A new chat buffer gets its filetype only after it is shown, hence FileType too.)
local function track_chat_windows()
  local bar = "%{%v:lua.codecompanion_agent_bar()%}"
  local function update_bars()
    local want = #open_chats() >= 2 and bar or ""
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      local chat = vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "codecompanion"
      if (chat or vim.wo[win].winbar == bar) and vim.wo[win].winbar ~= (chat and want or "") then
        vim.wo[win].winbar = chat and want or ""
      end
    end
  end
  vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
    callback = function(ev)
      update_bars()
      if vim.bo[ev.buf].filetype == "codecompanion" then
        chat_mru = vim.tbl_filter(function(b)
          return b ~= ev.buf
        end, chat_mru)
        table.insert(chat_mru, 1, ev.buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    pattern = { "CodeCompanionChatCreated", "CodeCompanionChatClosed" }, -- hidden chats count too
    callback = function()
      vim.schedule(update_bars) -- a closed chat leaves the registry only after this event
    end,
  })
end

-- Zoom: the chat (history and prompt) alone in a tab of its own; again goes back to its pane.
local function zoom_chat()
  local registry = require("codecompanion.interactions.shared.registry")
  local origin = vim.t.codecompanion_zoom
  if origin then
    if #vim.api.nvim_list_tabpages() == 1 then
      return vim.notify("The zoomed chat is the only tab", vim.log.levels.WARN)
    end
    local chat = current_chat()
    if chat and chat.ui:is_visible() then
      registry.get(chat.bufnr).hide({ keep_window = true })
    end
    vim.cmd("tabclose")
    if vim.api.nvim_tabpage_is_valid(origin) then
      vim.api.nvim_set_current_tabpage(origin)
    end
    return chat and show_chat(chat)
  end
  local chat = current_chat()
  if not chat then
    vim.cmd("CodeCompanionChat Toggle")
    chat = current_chat()
  end
  local tab = vim.api.nvim_get_current_tabpage()
  if chat.ui:is_visible() then
    local wins = #vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(chat.ui.winnr))
    if wins <= 2 then -- chat and its prompt are all there is: already full size
      return vim.api.nvim_set_current_win(chat.ui.winnr)
    end
    registry.get(chat.bufnr).hide()
  end
  vim.cmd("tabnew")
  vim.bo.bufhidden = "wipe"
  vim.t.codecompanion_zoom = tab
  registry.get(chat.bufnr).open({ winnr = vim.api.nvim_get_current_win() })
end

-- Your prompts in a chat (resumed history included), oldest first: { line, lines }. A prompt is
-- what sits under a "## Me" header, minus the context blockquote CodeCompanion puts first.
local function user_prompts(chat)
  local header = "## " .. require("codecompanion.config").interactions.chat.roles.user
  local lines = vim.api.nvim_buf_get_lines(chat.bufnr, 0, -1, false)
  local prompts, i = {}, 1
  while i <= #lines do
    if lines[i] == header then
      local first, body = nil, {}
      i = i + 1
      while i <= #lines and not lines[i]:match("^## ") do
        if first or (lines[i] ~= "" and not lines[i]:match("^>")) then
          first = first or i
          table.insert(body, lines[i])
        end
        i = i + 1
      end
      while #body > 0 and (body[#body] == "" or body[#body] == "---") do
        table.remove(body)
      end
      if first then
        table.insert(prompts, { line = first, lines = body })
      end
    else
      i = i + 1
    end
  end
  return prompts
end

-- Fuzzy-find the prompts you sent in the current chat; picking one shows the chat and puts the
-- cursor on that prompt.
local function find_prompt()
  local chat = current_chat()
  if not chat then
    return vim.notify("No AI chat open", vim.log.levels.WARN)
  end
  local items = {}
  for _, prompt in ipairs(user_prompts(chat)) do
    local text = vim.tbl_map(vim.trim, prompt.lines)
    -- newest first; pos is {row, col} as Snacks previews and jumps expect
    table.insert(items, 1, { text = table.concat(text, " "), buf = chat.bufnr, pos = { prompt.line, 0 } })
  end
  if #items == 0 then
    return vim.notify("No prompts in this chat yet", vim.log.levels.INFO)
  end
  Snacks.picker.pick({
    title = "My prompts · " .. chat.adapter.formatted_name,
    items = items,
    format = "text",
    preview = "file",
    confirm = function(picker, item)
      picker:close()
      if item then
        show_chat(chat)
        vim.api.nvim_win_set_cursor(chat.ui.winnr, item.pos)
        vim.cmd("normal! zt")
      end
    end,
  })
end

-- <C-p>/<C-n>: in the chat history, jump to the previous/next answer; in an empty prompt (or one
-- holding a recalled prompt), cycle through your earlier prompts, newest first, past the newest
-- back to an empty prompt.
local function prompt_nav(chat, dir)
  if vim.api.nvim_get_current_buf() == chat.bufnr then
    local user_header = "## " .. require("codecompanion.config").interactions.chat.roles.user
    local lines = vim.api.nvim_buf_get_lines(chat.bufnr, 0, -1, false)
    local i = vim.fn.line(".") + dir
    while i >= 1 and i <= #lines do
      if lines[i]:match("^## ") and lines[i] ~= user_header then
        vim.api.nvim_win_set_cursor(0, { i, 0 })
        return vim.cmd("normal! zt")
      end
      i = i + dir
    end
    return vim.notify(dir < 0 and "No earlier answer" or "No later answer", vim.log.levels.INFO)
  end

  local input = chat.ui.input
  if not input then
    return
  end
  local text = table.concat(vim.api.nvim_buf_get_lines(input.bufnr, 0, -1, false), "\n")
  if text ~= "" and text ~= chat._recalled then
    return vim.notify("Clear the prompt first to recall an earlier one", vim.log.levels.WARN)
  end
  local prompts = user_prompts(chat)
  if #prompts == 0 then
    return vim.notify("No earlier prompts in this chat", vim.log.levels.INFO)
  end
  local index = math.max(1, ((text ~= "" and chat._recall_index) or (#prompts + 1)) + dir)
  if index > #prompts then
    chat._recall_index, chat._recalled = nil, nil
    return vim.api.nvim_buf_set_lines(input.bufnr, 0, -1, false, {})
  end
  local lines = prompts[index].lines
  vim.api.nvim_buf_set_lines(input.bufnr, 0, -1, false, lines)
  chat._recall_index, chat._recalled = index, table.concat(lines, "\n")
  vim.api.nvim_win_set_cursor(0, { #lines, 0 })
end

-- A prompt sent while the agent is busy is queued (chat._btw) until the turn ends; show it in the
-- prompt window's bar so it isn't forgotten.
local function show_queue(chat)
  local input = chat.ui and chat.ui.input
  if not (input and input:is_visible()) then
    return
  end
  local queued = chat._btw
  vim.wo[input.winnr].winbar = queued
      and ("%%#DiagnosticWarn#⏳ Queued, sent when %s finishes:%%* %s"):format(
        chat.adapter.formatted_name,
        vim.trim(queued:match("[^\n]*")):gsub("%%", "%%%%")
      )
    or ""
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
    if
      chat.adapter.name == agent_name
      and conn
      and conn.session_id
      and not is_used(chat)
      and chat.ui.input:get_prompt() == "" -- keep a chat holding a draft for that draft
    then
      return chat
    end
  end
  require("codecompanion") -- set up (lazy-loads) the plugin when called before any chat existed
  local chat = require("codecompanion.interactions.chat").new({
    adapter = agent_name,
    hidden = true,
    buffer_context = require("codecompanion.utils.context").get(vim.api.nvim_get_current_buf(), {}),
  })
  if lister and lister:is_ready() then
    listers[agent_name] = nil
    lister.chat = chat
    chat.acp_connection = lister
    require("codecompanion.interactions.shared.watch").enable()
  end
  return chat
end

-- Put an unsent prompt saved with the chat back into its (empty) input
local function set_draft(chat, draft)
  if draft and draft ~= "" and chat.ui.input:get_prompt() == "" then
    chat.ui.input:add_prompt(draft)
  end
end

-- Open the chosen session in the chat pane: the chat it is already open in, or a chat that loads it.
-- opts: show = false keeps it hidden; draft = text for the input once loaded. Returns the chat.
local function open_session(item, opts)
  opts = opts or {}
  if item.chat then
    if opts.show ~= false then
      show_chat(item.chat)
    end
    return item.chat
  end
  local chat = chat_for(item.agent.name, listers[item.agent.name])
  if opts.show ~= false then
    show_chat(chat)
  end
  local function load()
    if opts.draft then -- loading clears the input, so put the draft back once it is done
      vim.api.nvim_create_autocmd("User", {
        pattern = "CodeCompanionACPChatRestored",
        callback = function(ev)
          if ev.data and ev.data.bufnr == chat.bufnr then
            set_draft(chat, opts.draft)
            return true
          end
        end,
      })
    end
    resume_chosen(chat, item.session)
    warm_listers() -- replace the lister this chat may have taken
  end
  if chat.acp_connection and chat.acp_connection.session_id then
    load()
    return chat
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
  return chat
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

-- Answer an agent's `elicitation/create` (Claude's AskUserQuestion, OpenCode/agy/Codex questions) with
-- popups: a select per choice field (multi-select loops until Done), an input for free text.
-- `<key>_custom` fields (Claude's per-question "Other" box) are offered as "Type my own answer".
local function answer_elicitation(conn, msg)
  local params = msg.params or {}
  alert(conn.adapter.formatted_name, "Has a question", "waiting")
  local function reply(result)
    conn:send_result(msg.id, result)
    alert(nil, nil, "working")
  end
  if params.mode == "url" then
    return vim.ui.select(
      { "Open " .. tostring(params.url), "Cancel" },
      { prompt = params.message or "Agent" },
      function(_, i)
        if i == 1 then
          vim.ui.open(params.url)
        end
        reply({ action = i == 1 and "accept" or "cancel" })
      end
    )
  end

  local schema = params.requestedSchema or {}
  local props = schema.properties or {}
  local required = {}
  for _, key in ipairs(schema.required or {}) do
    required[key] = true
  end
  local keys = vim.tbl_filter(function(key)
    return not (key:match("_custom$") and props[key:gsub("_custom$", "")])
  end, vim.tbl_keys(props))
  local function natural(key) -- JSON object order is lost in Lua: question_2 before question_10
    return (key:gsub("%d+", function(d)
      return ("%08d"):format(tonumber(d))
    end))
  end
  table.sort(keys, function(a, b)
    return natural(a) < natural(b)
  end)

  local content, index = {}, 0
  local ask
  local function own_answer(key, value, on_done)
    vim.ui.input({ prompt = "Your answer: " }, function(text)
      if text and text ~= "" then
        local custom = props[key .. "_custom"] and key .. "_custom"
        content[custom or key] = text
        if value ~= nil and custom then
          content[key] = value
        end
      end
      on_done()
    end)
  end
  ask = function()
    index = index + 1
    local key = keys[index]
    if not key then
      return reply({ action = "accept", content = content })
    end
    local prop = props[key]
    local prompt = (prop.title and prop.title ~= "Other" and prop.title .. ": " or "")
      .. (prop.description or (#keys == 1 and params.message) or params.message or key)
    local list = prop.type == "array" and prop.items or prop
    local options = {}
    for _, o in ipairs(list.oneOf or list.anyOf or {}) do
      table.insert(options, { value = o.const, label = o.title or tostring(o.const), desc = o.description })
    end
    for _, v in ipairs(list.enum or {}) do
      table.insert(options, { value = v, label = tostring(v) })
    end
    if prop.type == "boolean" then
      options = { { value = true, label = "Yes" }, { value = false, label = "No" } }
    end
    local custom = props[key .. "_custom"] ~= nil

    if #options == 0 then -- free text or number
      return vim.ui.input({ prompt = prompt .. " " }, function(text)
        if text == nil then
          return reply({ action = "cancel" })
        end
        local numeric = prop.type == "number" or prop.type == "integer"
        local value = numeric and tonumber(text) or (not numeric and text) or nil
        if text ~= "" and value ~= nil then
          content[key] = value
        elseif text ~= "" or required[key] then
          index = index - 1 -- not a number, or required and empty: ask again
        end
        ask()
      end)
    end

    local function label(o)
      return o.label .. ((o.desc and o.desc ~= o.label) and ("  — " .. o.desc) or "")
    end
    if prop.type ~= "array" then
      local items = vim.list_extend({}, options)
      if custom then
        table.insert(items, { own = true, label = "✎ Type my own answer" })
      end
      return vim.ui.select(items, { prompt = prompt, format_item = label }, function(choice)
        if not choice then
          return reply({ action = "cancel" })
        end
        if choice.own then
          return own_answer(key, nil, ask)
        end
        content[key] = choice.value
        ask()
      end)
    end

    local picked = {}
    local function pick()
      local items = {}
      for _, o in ipairs(options) do
        table.insert(items, { option = o, label = (picked[o] and "[x] " or "[ ] ") .. o.label, desc = o.desc })
      end
      if custom then
        table.insert(items, { own = true, label = "✎ Type my own answer" })
      end
      table.insert(items, { done = true, label = "✔ Done" })
      vim.ui.select(items, { prompt = prompt .. " (pick several, then Done)", format_item = label }, function(choice)
        if not choice then
          return reply({ action = "cancel" })
        end
        if choice.option then
          picked[choice.option] = not picked[choice.option] or nil
          return pick()
        end
        local values = {}
        for _, o in ipairs(options) do
          if picked[o] then
            table.insert(values, o.value)
          end
        end
        content[key] = values
        if choice.own then
          return own_answer(key, values, ask)
        end
        ask()
      end)
    end
    pick()
  end
  ask()
end

-- Esc twice (within a second) stops a running agent, like the agent TUIs; `q` still works too.
local esc_pressed_at = 0
local function esc_interrupt(chat)
  if vim.fn.mode() == "i" then
    vim.cmd("stopinsert")
  end
  if not (chat.current_request or chat.tool_orchestrator) then
    return vim.cmd("nohlsearch")
  end
  local now = vim.uv.now()
  if now - esc_pressed_at < 1000 then
    esc_pressed_at = 0
    return chat:stop()
  end
  esc_pressed_at = now
  vim.notify("Press Esc again to stop " .. chat.adapter.formatted_name, vim.log.levels.INFO)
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
  -- Permission requests (accept / always accept / reject / cancel) are answered with keys typed in
  -- the chat (g1..g4); also offer the same choices as a popup. Whichever is used first wins.
  local approval = require("codecompanion.interactions.chat.helpers.approval_prompt")
  local request = approval.request
  function approval.request(chat, opts)
    local on_done = request(chat, opts) -- also prepends the "view" choice to opts.choices
    local answered = false
    alert(chat.adapter.formatted_name, "Needs your approval", "waiting")
    vim.api.nvim_create_autocmd("User", {
      pattern = "CodeCompanionToolApprovalFinished",
      callback = function(ev)
        if ev.data and ev.data.bufnr == chat.bufnr then
          answered = true
          alert(nil, nil, "working")
          return true
        end
      end,
    })
    -- first line of the request as plain text: drop markdown emphasis and backslash escapes
    local what = vim.trim(((opts.prompt or ""):gsub("[`*]", ""):gsub("\\(%p)", "%1")):match("[^\n]*"))
    vim.schedule(function()
      if answered then
        return
      end
      vim.ui.select(opts.choices, {
        prompt = (opts.title or "Permission") .. (what ~= "" and (": " .. what) or ""),
        format_item = function(choice)
          return ("%s  (%s)"):format(choice.label, choice.keymap)
        end,
      }, function(choice)
        if not choice or answered then
          return
        end
        if not choice.preview then
          on_done(choice.label)
        end
        choice.callback()
      end)
    end)
    return on_done
  end

  -- CodeCompanion drops requests it doesn't know (leaving the agent waiting); answer questions here
  local handle = Connection.handle_incoming_request_or_notification
  function Connection:handle_incoming_request_or_notification(msg)
    if type(msg) == "table" and msg.method == "elicitation/create" and msg.id ~= nil then
      return vim.schedule(function()
        answer_elicitation(self, msg)
      end)
    end
    return handle(self, msg)
  end
  -- keep the queued-prompt bar in step with the queue
  local Chat = require("codecompanion.interactions.chat")
  for _, name in ipairs({ "btw", "_inject_btw" }) do
    local original = Chat[name]
    Chat[name] = function(self, ...)
      local result = original(self, ...)
      show_queue(self)
      return result
    end
  end
  local SplitPrompt = require("codecompanion.interactions.chat.prompt.split")
  local restore_queued = SplitPrompt.restore_queued
  function SplitPrompt:restore_queued()
    restore_queued(self)
    show_queue(self.chat)
  end

  -- the folder the agent works in: the cwd when its session was created or loaded (lualine)
  local establish_session = Connection._establish_session
  function Connection:_establish_session()
    local cwd = vim.fn.getcwd()
    local ok = establish_session(self)
    if ok then
      self._cwd = cwd
    end
    return ok
  end

  local load_session = Connection.load_session
  function Connection:load_session(session_id, opts)
    -- only the session a chat connected with is empty; a session it loaded before is real
    local empty = not self._loaded_session and self.session_id
    local ok = load_session(self, session_id, opts)
    self._loaded_session = self._loaded_session or ok
    if ok and empty and empty ~= session_id and can_delete(self) then
      self:send_rpc_request({ method = "session/delete", params = { sessionId = empty } })
    end
    return ok
  end
end

-- Chats survive LazyVim's session (persistence.nvim): on save, remember each used chat's agent and
-- session for this cwd and close the chat windows (mksession would keep them as empty windows); on
-- load, reopen those sessions as chats, showing the one that was visible.
local function chats_file()
  return vim.fn.stdpath("state") .. "/codecompanion-chats/" .. vim.fn.getcwd():gsub("[/\\:]", "%%") .. ".json"
end

local function read_chats()
  local ok, saved = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(chats_file()), ""))
  end)
  return ok and type(saved) == "table" and saved or {}
end

local restoring = {}
local function save_chats()
  -- chats of an agent that can't start now (Codex logged out) were never reopened: keep them
  local saved = vim.tbl_filter(function(entry)
    return not agent_available(entry.agent)
  end, read_chats())
  local pending = false
  for _, chat in ipairs(open_chats()) do
    local conn = chat.acp_connection
    local used = conn and conn.session_id and is_used(chat)
    local draft = chat.ui.input:get_prompt()
    pending = pending or (chat._restoring and not used)
    if used or draft ~= "" then
      table.insert(saved, {
        agent = chat.adapter.name,
        sessionId = used and conn.session_id or nil, -- an unused chat's empty session is deleted on quit
        title = used and chat.title or nil,
        visible = chat.ui:is_visible(),
        draft = draft ~= "" and draft or nil,
      })
    end
  end
  -- nothing to save: forget the record only if this Neovim reopened it (and the restore finished);
  -- a throwaway chat in a Neovim that never restored leaves the previous record alone
  if #saved > 0 or (next(restoring) and not pending) then
    local file = chats_file()
    vim.fn.mkdir(vim.fs.dirname(file), "p")
    vim.fn.writefile({ vim.json.encode(saved) }, file)
  end
  local registry = require("codecompanion.interactions.shared.registry")
  for _, chat in ipairs(open_chats()) do
    if chat.ui:is_visible() and #vim.api.nvim_tabpage_list_wins(0) > 1 then
      pcall(registry.get(chat.bufnr).hide)
    end
  end
end

local function restore_chats(open_default)
  local saved = read_chats()
  local open = chats_by_session()
  -- sessions first, so a draft-only chat (a new chat with an unsent prompt) can't be taken to load one
  table.sort(saved, function(a, b)
    return a.sessionId ~= nil and b.sessionId == nil
  end)
  for _, entry in ipairs(saved) do
    local agent = vim.iter(agents):find(function(a)
      return a.name == entry.agent
    end)
    local key = entry.sessionId or ("draft:%s:%s"):format(entry.agent, entry.draft)
    if agent and agent_available(agent.name) and not open[entry.sessionId or ""] and not restoring[key] then
      restoring[key] = true
      if entry.sessionId then
        local chat = open_session(
          { agent = agent, session = { sessionId = entry.sessionId, title = entry.title } },
          { show = entry.visible, draft = entry.draft }
        )
        chat._restoring = true -- save_chats keeps the old record while this still loads
      else
        local chat = chat_for(agent.name, listers[agent.name])
        set_draft(chat, entry.draft)
        if entry.visible then
          show_chat(chat)
        end
      end
    end
  end
  if open_default and not vim.iter(open_chats()):any(function(c)
    return c.ui:is_visible()
  end) then
    vim.cmd("CodeCompanionChat Toggle")
  end
end

-- Lualine: agent, session and working folder of the chat in this tab (or the last chat),
-- e.g. "󰚩 Claude Code · Fix the parser  󰉋 ~/dotfiles"
local function chat_status()
  local chat = current_chat()
  if not chat then
    return ""
  end
  local cwd = chat.acp_connection and chat.acp_connection._cwd
  local dir = cwd and ("  󰉋 %s"):format(vim.fn.fnamemodify(cwd, ":~")) or ""
  return ("󰚩 %s · %s%s"):format(chat.adapter.formatted_name, chat.title or "new session", dir)
end

-- Spinner notification while an agent works on a prompt (from <C-s> until the reply ends), plus
-- alert() for the desktop and workmux.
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
      busy[data.id] = true
      alert(nil, nil, "working")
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
  -- a toast's float lives in the tab it was drawn in, and Snacks only moves it when its size changes:
  -- close the running ones on a tab change (zoom) so the next frame draws them in the new tab
  vim.api.nvim_create_autocmd("TabEnter", {
    callback = function()
      for id in pairs(timers) do
        if _G.Snacks then
          Snacks.notifier.hide("codecompanion_" .. id)
        end
      end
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
      busy[data.id] = nil
      timer:stop()
      timer:close()
      local failed = data.status == "error"
      local cancelled = data.status == "cancelled"
      alert(name(data), not cancelled and (failed and "Failed" or "Turn finished") or nil, "done")
      vim.notify(
        name(data) .. (cancelled and " cancelled" or failed and " failed" or " done"),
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
      {
        "<leader>ac",
        function()
          if #open_chats() == 0 then
            restore_chats(true) -- first time: this project's saved chats (and drafts), else a new one
          else
            vim.cmd("CodeCompanionChat Toggle")
          end
        end,
        desc = "Toggle AI chat",
      },
      { "<leader>aa", "<cmd>CodeCompanionChat Add<cr>", mode = "x", desc = "Add selection to AI chat" },
      { "<leader>an", "<cmd>CodeCompanionChat<cr>", desc = "New AI chat" },
      { "<leader>ah", new_chat_with_agent, desc = "New AI chat with agent…" },
      { "<leader>as", switch_session, desc = "Switch AI session…" },
      { "<leader>ad", delete_session, desc = "Delete AI session…" },
      { "<leader>af", find_prompt, desc = "Find my prompt in the AI chat" },
      { "<leader>ap", "<cmd>CodeCompanionActions<cr>", mode = { "n", "x" }, desc = "AI action palette" },
      { "<leader>az", zoom_chat, desc = "Zoom AI chat (toggle)" },
    },
    opts = {
      adapters = {
        acp = {
          opts = { show_presets = false },
          opencode = function()
            return for_nvim(require("codecompanion.adapters").extend("opencode", {}))
          end,
          claude_code = function() -- `claude-agent-acp` reuses the `claude` login
            return for_nvim(require("codecompanion.adapters").extend("claude_code", {}))
          end,
          codex = function()
            return for_nvim(require("codecompanion.adapters").extend("codex", {
              defaults = { auth_method = "chat-gpt" }, -- the `codex` login; "api-key" uses OPENAI_API_KEY
            }))
          end,
          agy = function()
            local helpers = require("codecompanion.adapters.acp.helpers")
            return for_nvim({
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
            })
          end,
        },
        http = { opts = { show_presets = false } },
      },
      -- prompt in its own split under the chat; the history above stays read-only
      display = { chat = { window = { width = 0.6 }, input = { layout = "split" } } },
      -- `/` completes the agent's own commands, skills and MCP prompts (as in the agent TUIs);
      -- CodeCompanion's own slash commands (/file, /buffer, /resume…) move to `\`, and its `@`
      -- tools (unused by ACP agents) to `&`, so `@` completes files (lua/ai_chat_files.lua)
      opts = { triggers = { acp_slash_commands = "/", slash_commands = "\\", tools = "&" } },
      interactions = {
        chat = {
          adapter = "opencode",
          keymaps = {
            esc_interrupt = {
              modes = { n = "<Esc>", i = "<Esc>" },
              callback = esc_interrupt,
              description = "Esc Esc stops the agent",
            },
            prompt_previous = {
              modes = { n = "<C-p>" },
              callback = function(chat)
                prompt_nav(chat, -1)
              end,
              description = "Previous answer (history) / recall previous prompt (empty input)",
            },
            flip_chat = {
              modes = { n = { "<C-^>", "<C-6>" } },
              callback = flip_chat,
              description = "Previous AI chat (like <C-^> for buffers)",
            },
            prompt_next = {
              modes = { n = "<C-n>" },
              callback = function(chat)
                prompt_nav(chat, 1)
              end,
              description = "Next answer (history) / recall next prompt (input)",
            },
          },
        },
        inline = { adapter = "opencode" },
      },
    },
    config = function(_, opts)
      require("codecompanion").setup(opts)
      patch_connection()
    end,
    init = function()
      show_progress()
      vim.api.nvim_create_autocmd({ "FocusGained", "FocusLost" }, {
        callback = function(ev)
          focused = ev.event == "FocusGained"
        end,
      })
      -- save the chats with LazyVim's session (before mksession), or on quit when no session is
      -- active (persistence.nvim starts with the first file); once per quit
      local quit_saved = false
      local function save()
        if package.loaded["codecompanion"] and not quit_saved then
          quit_saved = vim.v.exiting ~= vim.NIL
          save_chats()
        end
      end
      vim.api.nvim_create_autocmd("User", { pattern = "PersistenceSavePre", callback = save })
      vim.api.nvim_create_autocmd("VimLeavePre", { callback = save })
      vim.api.nvim_create_autocmd("User", {
        pattern = "PersistenceLoadPost",
        callback = function()
          if vim.uv.fs_stat(chats_file()) then
            vim.schedule(function()
              restore_chats(false)
            end)
          end
        end,
      })
      track_chat_windows()
      vim.api.nvim_create_user_command("CodeCompanionZoom", zoom_chat, { desc = "Zoom the AI chat (toggle)" })
      -- sesh's editor window: the chats saved for this cwd, or a fresh chat
      vim.api.nvim_create_user_command("CodeCompanionRestore", function()
        restore_chats(true)
      end, { desc = "Reopen this project's saved AI chats (or a new chat)" })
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
    -- CodeCompanion lists commands and skills as "Function" items; without this, accepting one
    -- appends "()" (`/ponytail-review()`)
    "saghen/blink.cmp",
    opts = {
      completion = {
        accept = { auto_brackets = { blocked_filetypes = { "codecompanion", "codecompanion_chat_input" } } },
      },
      sources = {
        providers = { ai_chat_files = { name = "Files", module = "ai_chat_files" } },
        per_filetype = { codecompanion_chat_input = { inherit_defaults = true, "ai_chat_files" } },
      },
    },
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        chat_status,
        cond = function()
          return chat_status() ~= ""
        end,
      })
    end,
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = {
      file_types = { "markdown", "codecompanion" },
      -- In the read-only chat history, keep every table row a real, rendered line: wrapping wide
      -- tables draws them as virtual lines the cursor can't enter, and anti-conceal swaps the row
      -- under the cursor back to raw markdown; both made the cursor jump around in tables.
      overrides = {
        filetype = { codecompanion = { anti_conceal = { enabled = false }, pipe_table = { wrap = false } } },
      },
    },
  },
}
