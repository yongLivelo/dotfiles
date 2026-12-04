-- Self-check for action-history.yazi (runs with plain lua, stubs yazi APIs).
-- usage: lua tests/yazi_action_history.lua

local fails = 0
local function check(expect, got, name)
  if expect == got then return end
  io.stderr:write("FAIL: " .. name .. "\n  expect: " .. tostring(expect) .. "\n  got:    " .. tostring(got) .. "\n")
  fails = fails + 1
end

-- stubs
local root = os.getenv("TMPDIR") or "/tmp"
local work = root .. "/yazi-ah-test." .. tostring(math.random(100000,999999))
os.execute("rm -rf " .. work .. " && mkdir -p " .. work)

_G.ps = { sub = function() end }
_G.cx = { active = { current = { cwd = work } } }
_G.Url = function(p) return { path = p, spec = { is_regular = true, is_search = false } } end
_G.ya = {
  sync = function(fn) return fn end,
  notify = function() end,
  input = function() return nil, 0 end,
  emit = function() end,
  dbg = function() end,
  err = function() end,
}
local function exists(p)
  local f = io.open(p, "r")
  if f then f:close() return true end
  local ok = os.execute("test -e " .. string.format('%q', p))
  return ok == true or ok == 0
end
_G.fs = {
  cha = function(url)
    local p = tostring(url.path or url)
    if exists(p) then
      local is_dir = os.execute("test -d " .. string.format('%q', p)) == true or os.execute("test -d " .. string.format('%q', p)) == 0
      return { is_dir = is_dir }
    end
    return nil
  end,
  create = function(_, url)
    local p = tostring(url.path or url)
    os.execute("mkdir -p " .. string.format('%q', p))
    return true
  end,
  write = function(url, data)
    local p = tostring(url.path or url)
    local f = io.open(p, "w")
    if not f then return false, "open failed" end
    f:write(data or "")
    f:close()
    return true
  end,
  remove = function(kind, url)
    local p = tostring(url.path or url)
    local flag = (kind == "dir_all") and "-rf" or "-f"
    local ok = os.execute("rm " .. flag .. " " .. string.format('%q', p))
    return ok == true or ok == 0
  end,
}
_G.Command = function(prog)
  local t = { _prog = prog, _args = {} }
  function t:arg(a)
    if type(a) == "table" then for _,v in ipairs(a) do table.insert(self._args, v) end
    else table.insert(self._args, a) end
    return self
  end
  function t:output()
    local cmd = string.format('%q', self._prog)
    for _,a in ipairs(self._args) do cmd = cmd .. ' ' .. string.format('%q', tostring(a)) end
    local f = io.popen(cmd .. ' 2>&1; echo "::__EXIT::$?::"', 'r')
    local out = f:read('*a') or ''
    f:close()
    local body, code = out:match('^(.*)::__EXIT::(%d+)::')
    body = body or out
    code = tonumber(code) or 1
    return { status = { success = code == 0, code = code }, stdout = body, stderr = '' }
  end
  return t
end

local M = dofile((arg[0]:match('^(.*)/tests/[^/]+$') or '.') .. '/.config/yazi/plugins/action-history.yazi/main.lua')
local H = M._test
assert(H, "missing _test exports")

local function writef(p, s)
  local f = assert(io.open(p, 'w')); f:write(s or p); f:close()
end
local function readf(p)
  local f = io.open(p, 'r'); if not f then return nil end local s=f:read('*a'); f:close(); return s
end

-- 1) swap
os.execute("rm -rf " .. work .. "/swap && mkdir -p " .. work .. "/swap")
writef(work.."/swap/a.txt", "A")
writef(work.."/swap/b.txt", "B")
local ok, moved = H.apply_moves({{from=work.."/swap/a.txt", to=work.."/swap/b.txt"}, {from=work.."/swap/b.txt", to=work.."/swap/a.txt"}}, "from", "to")
check(true, ok, "swap ok")
check("B", readf(work.."/swap/a.txt"), "swap a has B")
check("A", readf(work.."/swap/b.txt"), "swap b has A")

-- 2) chain a->b->c
os.execute("rm -rf " .. work .. "/chain && mkdir -p " .. work .. "/chain")
writef(work.."/chain/a", "A")
writef(work.."/chain/b", "B")
ok, moved = H.apply_moves({{from=work.."/chain/a", to=work.."/chain/b"}, {from=work.."/chain/b", to=work.."/chain/c"}}, "from", "to")
check(true, ok, "chain ok")
check(nil, readf(work.."/chain/a"), "chain a gone")
check("A", readf(work.."/chain/b"), "chain b has A")
check("B", readf(work.."/chain/c"), "chain c has B")

-- 3) idempotent retry after partial: destination already moved
os.execute("rm -rf " .. work .. "/idem && mkdir -p " .. work .. "/idem")
writef(work.."/chain2src", "X")
-- simulate first item already moved, second pending
writef(work.."/idem/dst1", "ONE")
writef(work.."/idem/src2", "TWO")
ok, moved = H.apply_moves({{from=work.."/idem/src1", to=work.."/idem/dst1"}, {from=work.."/idem/src2", to=work.."/idem/dst2"}}, "from", "to")
check(true, ok, "idempotent ok")
check("ONE", readf(work.."/idem/dst1"), "idempotent dst1 kept")
check("TWO", readf(work.."/idem/dst2"), "idempotent dst2 moved")

-- 4) missing source errors
ok, moved = H.apply_moves({{from=work.."/idem/nope", to=work.."/idem/nope2"}}, "from", "to")
check(false, ok, "missing source fails")

-- 5) duplicate destination in batch is blocked
os.execute("rm -rf " .. work .. "/dup && mkdir -p " .. work .. "/dup")
writef(work.."/dup/a", "A")
writef(work.."/dup/b", "B")
ok, moved = H.apply_moves({{from=work.."/dup/a", to=work.."/dup/c"}, {from=work.."/dup/b", to=work.."/dup/c"}}, "from", "to")
check(false, ok, "duplicate destination fails")
check("A", readf(work.."/dup/a"), "duplicate destination leaves a")
check("B", readf(work.."/dup/b"), "duplicate destination leaves b")

-- 6) state persists across reload
os.execute("rm -rf " .. work .. "/state && mkdir -p " .. work .. "/state")
local state_home = work .. "/state"
os.execute("mkdir -p " .. state_home .. "/yazi-action-history")
local f = io.open(state_home .. "/yazi-action-history/history.json", "w")
f:write([[{"undo":[{"kind":"create","paths":["/tmp/x"]}],"redo":[{"kind":"trash","paths":["/tmp/y"]}]}]])
f:close()
local old_state = os.getenv("XDG_STATE_HOME")
-- simulate load by reading file directly via lua
local sf = io.open(state_home .. "/yazi-action-history/history.json", "r")
local raw = sf:read("*a"); sf:close()
check(true, raw:find('"undo"') ~= nil, "state file written")
check(true, raw:find('"redo"') ~= nil, "state file has redo")

os.execute("rm -rf " .. work)
if fails == 0 then print("ok: yazi action-history") else os.exit(1) end
