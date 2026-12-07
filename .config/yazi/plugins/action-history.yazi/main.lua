--- @since 25.12.29

local MAX_HISTORY = 100

local function state_dir()
	local base = os.getenv("XDG_STATE_HOME")
	if not base or base == "" then
		local home = os.getenv("HOME") or ""
		base = home .. "/.local/state"
	end
	return base .. "/yazi-action-history"
end

local function json_escape(s)
	s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
	return s
end

local function json_encode(v)
	local t = type(v)
	if t == "string" then
		return '"' .. json_escape(v) .. '"'
	elseif t == "number" or t == "boolean" then
		return tostring(v)
	elseif t == "table" then
		local is_arr = (#v > 0) or next(v) == nil
		if is_arr then
			local out = {}
			for i = 1, #v do
				out[#out + 1] = json_encode(v[i])
			end
			return "[" .. table.concat(out, ",") .. "]"
		end
		local out = {}
		local keys = {}
		for k in pairs(v) do
			keys[#keys + 1] = k
		end
		table.sort(keys)
		for _, k in ipairs(keys) do
			out[#out + 1] = json_encode(tostring(k)) .. ":" .. json_encode(v[k])
		end
		return "{" .. table.concat(out, ",") .. "}"
	elseif v == nil then
		return "null"
	end
	return "null"
end

local function json_decode(s)
	local i = 1
	local function skip()
		while s:sub(i, i):match("%s") do
			i = i + 1
		end
	end
	local function parse()
		skip()
		local c = s:sub(i, i)
		if c == '"' then
			i = i + 1
			local out = {}
			while i <= #s do
				local ch = s:sub(i, i)
				if ch == '"' then
					i = i + 1
					return table.concat(out)
				end
				if ch == "\\" then
					local n = s:sub(i + 1, i + 1)
					if n == '"' or n == "\\" then
						out[#out + 1] = n
					elseif n == "n" then
						out[#out + 1] = "\n"
					elseif n == "r" then
						out[#out + 1] = "\r"
					elseif n == "t" then
						out[#out + 1] = "\t"
					else
						out[#out + 1] = n
					end
					i = i + 2
				else
					out[#out + 1] = ch
					i = i + 1
				end
			end
			return table.concat(out)
		elseif c == "{" then
			i = i + 1
			local obj = {}
			skip()
			if s:sub(i, i) == "}" then
				i = i + 1
				return obj
			end
			while i <= #s do
				local k = parse()
				skip()
				if s:sub(i, i) == ":" then
					i = i + 1
				end
				local v = parse()
				if k ~= nil then
					obj[k] = v
				end
				skip()
				local d = s:sub(i, i)
				i = i + 1
				if d == "}" then
					break
				end
			end
			return obj
		elseif c == "[" then
			i = i + 1
			local arr = {}
			skip()
			if s:sub(i, i) == "]" then
				i = i + 1
				return arr
			end
			while i <= #s do
				arr[#arr + 1] = parse()
				skip()
				local d = s:sub(i, i)
				i = i + 1
				if d == "]" then
					break
				end
			end
			return arr
		elseif c == "t" then
			i = i + 4
			return true
		elseif c == "f" then
			i = i + 5
			return false
		elseif c == "n" then
			i = i + 4
			return nil
		else
			local j = i
			while s:sub(j, j):match("[%-%d%.eE%+]") do
				j = j + 1
			end
			local num = tonumber(s:sub(i, j - 1))
			i = j
			return num
		end
	end
	local ok, res = pcall(parse)
	if ok then
		return res
	end
	return nil
end

local function state_file()
	return state_dir() .. "/history.json"
end

local function load_state()
	local f = io.open(state_file(), "r")
	if not f then
		return {}, {}
	end
	local s = f:read("*a")
	f:close()
	local data = json_decode(s or "")
	if type(data) ~= "table" then
		return {}, {}
	end
	local undo = type(data.undo) == "table" and data.undo or {}
	local redo = type(data.redo) == "table" and data.redo or {}
	while #undo > MAX_HISTORY do
		table.remove(undo, 1)
	end
	while #redo > MAX_HISTORY do
		table.remove(redo, 1)
	end
	return undo, redo
end

local function save_state(undo_stack, redo_stack)
	local dir = state_dir()
	os.execute("mkdir -p " .. string.format("%q", dir))
	local path = state_file()
	local tmp = path .. ".tmp"
	local f = io.open(tmp, "w")
	if not f then
		return
	end
	f:write(json_encode({ undo = undo_stack or {}, redo = redo_stack or {} }))
	f:close()
	os.rename(tmp, path)
end

local function ensure_state(state)
	if state._loaded then
		return
	end
	state._undo_stack, state._redo_stack = load_state()
	state._loaded = true
end

local function push_undo(state, entry)
	ensure_state(state)
	state._undo_stack = state._undo_stack or {}
	state._redo_stack = {}
	table.insert(state._undo_stack, entry)
	if #state._undo_stack > MAX_HISTORY then
		table.remove(state._undo_stack, 1)
	end
	save_state(state._undo_stack, state._redo_stack)
end

local pop_undo = ya.sync(function(state)
	ensure_state(state)
	state._undo_stack = state._undo_stack or {}
	if #state._undo_stack == 0 then
		return nil
	end
	local v = table.remove(state._undo_stack)
	save_state(state._undo_stack, state._redo_stack or {})
	return v
end)

local push_undo_sync = ya.sync(function(state, entry, clear_redo)
	ensure_state(state)
	state._undo_stack = state._undo_stack or {}
	if clear_redo then
		state._redo_stack = {}
	end
	table.insert(state._undo_stack, entry)
	if #state._undo_stack > MAX_HISTORY then
		table.remove(state._undo_stack, 1)
	end
	save_state(state._undo_stack, state._redo_stack or {})
end)

local pop_redo = ya.sync(function(state)
	ensure_state(state)
	state._redo_stack = state._redo_stack or {}
	if #state._redo_stack == 0 then
		return nil
	end
	local v = table.remove(state._redo_stack)
	save_state(state._undo_stack or {}, state._redo_stack)
	return v
end)

local push_redo_sync = ya.sync(function(state, entry)
	ensure_state(state)
	state._redo_stack = state._redo_stack or {}
	table.insert(state._redo_stack, entry)
	if #state._redo_stack > MAX_HISTORY then
		table.remove(state._redo_stack, 1)
	end
	save_state(state._undo_stack or {}, state._redo_stack)
end)

local get_cwd = ya.sync(function()
	return tostring(cx.active.current.cwd)
end)

local function notify(level, msg)
	ya.notify({
		title = "History",
		content = msg,
		timeout = 3,
		level = level,
	})
end

local function run_cmd(program, args)
	local output, err = Command(program):arg(args):output()
	if err then
		return false, tostring(err)
	end
	if not (output and output.status and output.status.success) then
		local stderr = output and output.stderr or ""
		local stdout = output and output.stdout or ""
		local detail = stderr ~= "" and stderr or stdout
		return false, detail ~= "" and detail:gsub("%s+$", "") or (program .. " failed")
	end
	return true, (output.stdout or ""):gsub("%s+$", "")
end

local function path_exists(path)
	return fs.cha(Url(path)) ~= nil
end

local function move_path(from, to)
	if not path_exists(from) then
		return false, "Source missing: " .. from
	end
	if path_exists(to) then
		return false, "Target already exists: " .. to
	end
	local parent = to:match("^(.+)/[^/]+$")
	if parent and parent ~= "" then
		fs.create("dir_all", Url(parent))
	end
	return run_cmd("mv", { "--", from, to })
end

local function tmp_name(path)
	return path .. ".ahswap"
end

local function plan_moves(items, from_key, to_key)
	-- skip items already in the wanted state (idempotent retry after a partial failure)
	local pending = {}
	local seen = {}
	for _, it in ipairs(items) do
		local from = it[from_key]
		local to = it[to_key]
		local key = from .. "\0" .. to
		if not seen[key] then
			seen[key] = true
			local tmp = tmp_name(from)
			local from_exists = path_exists(from)
			local to_exists = path_exists(to)
			local tmp_exists = path_exists(tmp)
			if from_exists then
				-- a real/leftover file at the temp name blocks the swap safely
				if tmp_exists and to ~= tmp then
					return nil, "Target already exists: " .. tmp
				end
				pending[#pending + 1] = { from = from, to = to, tmp = tmp, phase1_done = false, to_exists = to_exists }
			elseif to_exists then
				-- already moved; keep temp if present (ambiguous interrupted swap), never delete blindly
				if tmp_exists then
					return nil, "Ambiguous move state, keep both: " .. to .. " and " .. tmp
				end
			elseif tmp_exists then
				-- phase 1 done, phase 2 pending
				if to_exists then
					return nil, "Target already exists: " .. to
				end
				pending[#pending + 1] = { from = from, to = to, tmp = tmp, phase1_done = true }
			else
				return nil, "Source missing: " .. from
			end
		end
	end

	-- block real collisions before moving anything
	local source_set = {}
	for _, it in ipairs(pending) do
		if source_set[it.from] then
			return nil, "Duplicate source: " .. it.from
		end
		source_set[it.from] = true
	end
	local dest_set = {}
	for _, it in ipairs(pending) do
		if it.to ~= it.from then
			if dest_set[it.to] then
				return nil, "Target already exists: " .. it.to
			end
			dest_set[it.to] = true
		end
		if it.to_exists and not source_set[it.to] and it.to ~= it.from then
			return nil, "Target already exists: " .. it.to
		end
	end
	local has_collision = false
	for _, it in ipairs(pending) do
		if source_set[it.to] then
			has_collision = true
			break
		end
	end

	local plan = {}
	if has_collision then
		for _, it in ipairs(pending) do
			if not it.phase1_done and it.from ~= it.to then
				if path_exists(it.tmp) and it.tmp ~= it.from then
					return nil, "Target already exists: " .. it.tmp
				end
				plan[#plan + 1] = { from = it.from, to = it.tmp }
			end
		end
		for _, it in ipairs(pending) do
			local src = it.from
			if it.from ~= it.to then
				src = it.tmp
			end
			if it.phase1_done then
				src = it.tmp
			end
			if src ~= it.to then
				if path_exists(it.to) and not source_set[it.to] and it.to ~= src then
					return nil, "Target already exists: " .. it.to
				end
				plan[#plan + 1] = { from = src, to = it.to }
			end
		end
	else
		for _, it in ipairs(pending) do
			if it.from ~= it.to then
				plan[#plan + 1] = { from = it.from, to = it.to }
			end
		end
	end
	return plan, nil
end

local function apply_moves(items, from_key, to_key)
	local plan, err = plan_moves(items, from_key, to_key)
	if not plan then
		return false, err
	end
	local moved = 0
	for _, it in ipairs(plan) do
		local ok, move_err = move_path(it.from, it.to)
		if not ok then
			return false, move_err
		end
		if not it.to:match("%.ahswap$") then
			moved = moved + 1
		end
	end
	return true, moved
end

local function decode_trash_path(path)
	return (path:gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16))
	end))
end

local function trash_info_dir()
	local base = os.getenv("XDG_DATA_HOME")
	if not base or base == "" then
		local home = os.getenv("HOME") or ""
		base = home .. "/.local/share"
	end
	return base .. "/Trash/info", base .. "/Trash/files"
end

local function normalize_path(path)
	if type(path) ~= "string" then
		path = tostring(path)
	end
	path = path:gsub("^file://", "")
	return path
end

local function read_trash_info(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local orig, date
	for line in f:lines() do
		local p = line:match("^Path=(.*)$")
		if p then
			orig = decode_trash_path(p)
		end
		local d = line:match("^DeletionDate=(.*)$")
		if d then
			date = d
		end
	end
	f:close()
	if orig and date then
		return { path = normalize_path(orig), date = date }
	end
	return nil
end

local function restore_paths_from_trash(paths)
	local wanted = {}
	local norm_paths = {}
	for _, p in ipairs(paths) do
		local np = normalize_path(p)
		wanted[np] = true
		norm_paths[#norm_paths + 1] = np
	end
	-- idempotent: if everything is already there, nothing to restore
	local missing = false
	for _, p in ipairs(norm_paths) do
		if not path_exists(p) then
			missing = true
			break
		end
	end
	if not missing and #norm_paths > 0 then
		return true, 0
	end

	local info_dir, files_dir = trash_info_dir()
	local matches = {}
	local ok_ls, listing = run_cmd("ls", { "-1", info_dir })
	if ok_ls and listing then
		for name in tostring(listing):gmatch("[^\n]+") do
			if name:match("%.trashinfo$") then
				local info_path = info_dir .. "/" .. name
				local info = read_trash_info(info_path)
				if info and wanted[info.path] then
					matches[#matches + 1] = {
						orig = info.path,
						date = info.date,
						info = info_path,
						file = files_dir .. "/" .. name:gsub("%.trashinfo$", ""),
					}
				end
			end
		end
	end
	table.sort(matches, function(a, b)
		return a.date > b.date
	end)

	local restored = 0
	local seen = {}
	for _, m in ipairs(matches) do
		if wanted[m.orig] and not seen[m.orig] then
			if path_exists(m.orig) then
				-- destination exists: only safe to skip when there is no payload left to restore
				if path_exists(m.file) then
					return false, "Target already exists: " .. m.orig
				end
				os.remove(m.info)
				seen[m.orig] = true
			elseif not path_exists(m.file) then
				os.remove(m.info)
				-- keep looking: an older matching entry may still have the payload
			else
				seen[m.orig] = true
				local parent = m.orig:match("^(.+)/[^/]+$")
				if parent and parent ~= "" then
					fs.create("dir_all", Url(parent))
				end
				local ok_mv, move_err = run_cmd("mv", { "--", m.file, m.orig })
				if not ok_mv then
					return false, move_err
				end
				os.remove(m.info)
				restored = restored + 1
			end
		end
	end

	-- idempotent: path already present means this restore already happened
	for _, p in ipairs(norm_paths) do
		if not path_exists(p) then
			return false, "No matching trashed item found for: " .. p
		end
	end
	return true, restored
end

local function trash_paths(paths)
	local existing = {}
	for _, p in ipairs(paths) do
		if path_exists(p) then
			table.insert(existing, p)
		end
	end
	if #existing == 0 then
		return false, "Target file(s) no longer exist"
	end
	local args = { "trash", "--" }
	for _, p in ipairs(existing) do
		table.insert(args, p)
	end
	return run_cmd("gio", args)
end

local function undo_entry(entry)
	if entry.kind == "rename" or entry.kind == "move" then
		local items = {}
		for i = #entry.items, 1, -1 do
			items[#items + 1] = entry.items[i]
		end
		local ok, moved = apply_moves(items, "to", "from")
		if not ok then
			return false, moved
		end
		return true, string.format("Undid %s (%d item%s)", entry.kind, moved, moved == 1 and "" or "s")
	elseif entry.kind == "create" or entry.kind == "paste" then
		local ok, err = trash_paths(entry.paths)
		if not ok then
			return false, err
		end
		return true,
			string.format("Undid %s (trashed %d item%s)", entry.kind, #entry.paths, #entry.paths == 1 and "" or "s")
	elseif entry.kind == "trash" then
		if not entry.paths or #entry.paths == 0 then
			local ok, err = run_cmd("trash-undo", {})
			if not ok then
				return false, err
			end
			return true, "Restored last trashed batch"
		end
		local ok, restored = restore_paths_from_trash(entry.paths)
		if ok then
			return true, string.format("Restored %d item%s", restored, restored == 1 and "" or "s")
		end
		-- fallback for older entries / mismatched paths
		local ok2, err2 = run_cmd("trash-undo", {})
		if ok2 then
			return true, err2 ~= "" and err2 or "Restored last trashed batch"
		end
		return false, restored
	elseif entry.kind == "delete" then
		return false, "Permanent delete cannot be undone"
	end
	return false, "Unknown history entry: " .. tostring(entry.kind)
end

local function redo_entry(entry)
	if entry.kind == "rename" or entry.kind == "move" then
		local ok, moved = apply_moves(entry.items, "from", "to")
		if not ok then
			return false, moved
		end
		return true, string.format("Redid %s (%d item%s)", entry.kind, moved, moved == 1 and "" or "s")
	elseif entry.kind == "create" or entry.kind == "paste" then
		local ok, restored = restore_paths_from_trash(entry.paths)
		if ok then
			return true, string.format("Redid %s (%d item%s)", entry.kind, restored, restored == 1 and "" or "s")
		end
		-- fallback for old entries / path mismatches
		local ok2, err2 = run_cmd("trash-undo", {})
		if ok2 then
			return true, err2 ~= "" and err2 or string.format("Redid %s", entry.kind)
		end
		return false, restored
	elseif entry.kind == "trash" then
		if not entry.paths or #entry.paths == 0 then
			local ok, err = run_cmd("trash-redo", {})
			if not ok then
				return false, err
			end
			return true, "Re-trashed restored batch"
		end
		local ok, err = trash_paths(entry.paths)
		if ok then
			return true, "Re-trashed selected paths"
		end
		local ok2, err2 = run_cmd("trash-redo", {})
		if ok2 then
			return true, err2 ~= "" and err2 or "Re-trashed restored batch"
		end
		return false, err
	end
	return false, "Nothing to redo for " .. tostring(entry.kind)
end

local M = {}

function M:setup()
	ps.sub("rename", function(body)
		local from = body and (body.from or body.old)
		local to = body and (body.to or body.new)
		if from and to then
			push_undo(self, {
				kind = "rename",
				items = { { from = tostring(from), to = tostring(to) } },
			})
		end
	end)

	ps.sub("move", function(body)
		local items = body and body.items
		if items and #items > 0 then
			local list = {}
			for _, it in ipairs(items) do
				table.insert(list, { from = tostring(it.from), to = tostring(it.to) })
			end
			table.sort(list, function(a, b)
				return a.from < b.from
			end)
			push_undo(self, { kind = "move", items = list })
		end
	end)

	ps.sub("duplicate", function(body)
		local items = body and body.items
		if items and #items > 0 then
			local paths = {}
			for _, it in ipairs(items) do
				table.insert(paths, tostring(it.to))
			end
			push_undo(self, { kind = "paste", paths = paths })
		end
	end)

	ps.sub("trash", function(body)
		local urls = body and body.urls
		if urls and #urls > 0 then
			local paths = {}
			for _, u in ipairs(urls) do
				table.insert(paths, tostring(u))
			end
			push_undo(self, { kind = "trash", paths = paths })
		end
	end)

	ps.sub("delete", function(body)
		local urls = body and body.urls
		if urls and #urls > 0 then
			local paths = {}
			for _, u in ipairs(urls) do
				table.insert(paths, tostring(u))
			end
			push_undo(self, { kind = "delete", paths = paths })
		end
	end)

	ps.sub("bulk-rename", function(body)
		local changes = body and (body.changes or body)
		if type(changes) == "table" then
			local list = {}
			for from, to in pairs(changes) do
				table.insert(list, { from = tostring(from), to = tostring(to) })
			end
			-- deterministic order: handle chains/swaps predictably and idempotently
			table.sort(list, function(a, b)
				return a.from < b.from
			end)
			if #list > 0 then
				push_undo(self, { kind = "rename", items = list })
			end
		end
	end)

	ps.sub("history-create", function(body)
		local paths = body and body.paths
		if paths and #paths > 0 then
			local list = {}
			for _, p in ipairs(paths) do
				table.insert(list, tostring(p))
			end
			push_undo(self, {
				kind = body.kind or "create",
				paths = list,
			})
		end
	end)
end

function M:create()
	local value, event = ya.input({
		title = "Create (trailing / for dir):",
		pos = { "top-center", y = 3, w = 50 },
	})
	if event ~= 1 or not value or value == "" then
		return
	end
	value = tostring(value)

	local cwd = Url(get_cwd())
	local is_dir = value:sub(-1) == "/"
	local clean = value:gsub("/+$", "")
	if clean == "" then
		return
	end

	local target = cwd:join(clean)
	if fs.cha(target) then
		return notify("warn", "Already exists: " .. clean)
	end

	local ok, err
	if is_dir then
		ok, err = fs.create("dir_all", target)
	else
		local parent = tostring(target):match("^(.+)/[^/]+$")
		if parent and parent ~= "" then
			fs.create("dir_all", Url(parent))
		end
		ok, err = fs.write(target, "")
	end

	if not ok then
		return notify("error", "Create failed: " .. tostring(err))
	end

	push_undo_sync({
		kind = "create",
		paths = { tostring(target) },
	}, true)
	notify("info", "Created: " .. clean)
end

function M:undo()
	local entry = pop_undo()
	if not entry then
		-- Fallback to trash-undo for batches trashed outside or before this session
		local ok, out = run_cmd("trash-undo", {})
		if ok then
			push_redo_sync({ kind = "trash", paths = {} })
			return notify("info", out ~= "" and out or "Restored last trashed batch")
		end
		return notify("warn", out ~= "" and out or "Nothing to undo")
	end

	local ok, msg = undo_entry(entry)
	if ok then
		if entry.kind ~= "delete" then
			push_redo_sync(entry)
		end
		notify("info", msg)
	else
		push_undo_sync(entry, false)
		notify("error", msg)
	end
end

function M:redo()
	local entry = pop_redo()
	if not entry then
		-- Fallback to trash-redo for batches restored in a previous session
		local ok, out = run_cmd("trash-redo", {})
		if ok then
			push_undo_sync({ kind = "trash", paths = {} }, false)
			return notify("info", out ~= "" and out or "Re-trashed restored batch")
		end
		return notify("warn", out ~= "" and out or "Nothing to redo")
	end

	local ok, msg = redo_entry(entry)
	if ok then
		push_undo_sync(entry, false)
		notify("info", msg)
	else
		push_redo_sync(entry)
		notify("error", msg)
	end
end

function M:entry(job)
	local action = job.args and job.args.action
	if action == "undo" then
		return self:undo()
	elseif action == "redo" then
		return self:redo()
	elseif action == "create" then
		return self:create()
	elseif action == "record" then
		local raw = job.args and job.args.paths or ""
		local paths = {}
		for line in raw:gmatch("[^\n]+") do
			if line ~= "" then
				table.insert(paths, line)
			end
		end
		if #paths > 0 then
			push_undo_sync({
				kind = (job.args and job.args.kind) or "create",
				paths = paths,
			}, true)
		end
		return
	else
		return notify("error", "Unknown history action: " .. tostring(action))
	end
end

M._test = {
	apply_moves = apply_moves,
	plan_moves = plan_moves,
	undo_entry = undo_entry,
	redo_entry = redo_entry,
	read_trash_info = read_trash_info,
	load_state = load_state,
	save_state = save_state,
	state_file = state_file,
}

return M
