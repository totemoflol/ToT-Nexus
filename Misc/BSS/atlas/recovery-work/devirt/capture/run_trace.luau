-- Run the REAL captured VM offline in the Luau CLI with a permissive stub environment and
-- trace the root prototype (id 1).  This is a measuring tool, not a loader: it executes the
-- Atlas payload against dummy Roblox globals and stops after MAXSTEPS interpreter steps.
--
-- Output lines:
--   R <pc> <opcode> <idx=value ...>   one per root instruction executed (numeric registers)
--   INSTKEYS id c q                   closure instantiations (the keys the child receives)
--   FP id kind e P #p #s T            prototype fingerprints
--   SEQ / PCOUNT                      which prototype ran when / how many steps each took
local chunk = require("./vm_trace")
local b64 = require("./vm_b64")

local DUMMY
DUMMY = setmetatable({}, {
  __index = function() return DUMMY end,
  __newindex = function() end,
  __call = function() return DUMMY end,
  __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end,
  __div = function() return 0 end, __mod = function() return 0 end, __pow = function() return 0 end,
  __unm = function() return 0 end, __concat = function() return "" end, __len = function() return 0 end,
  __lt = function() return false end, __le = function() return false end, __eq = function() return false end,
  __tostring = function() return "dummy" end,
})
local NAMEOF = {}
local function cc(f, name)
  local w = coroutine.wrap(function(...)
    local args = table.pack(...)
    while true do args = table.pack(coroutine.yield(f(table.unpack(args, 1, args.n)))) end
  end)
  NAMEOF[w] = name
  return w
end
local STUB = {
  task = {wait = function() return 0 end, spawn = function() return DUMMY end, defer = function() return DUMMY end,
          delay = function() return DUMMY end, cancel = function() end},
  wait = function() return 0 end, warn = function() end,
  iscclosure = function(f) return type(f) == "function" and (NAMEOF[f] ~= nil or debug.info(f, "s") == "[C]") end,
  islclosure = function(f) return type(f) == "function" and NAMEOF[f] == nil and debug.info(f, "s") ~= "[C]" end,
  identifyexecutor = function() return "Delta", "1.0" end,
  newcclosure = function(f) return f end,
  isfunctionhooked = function() return false end,
  getthreadidentity = function() return 8 end, setthreadidentity = function() end,
  checkcaller = function() return true end,
  clonefunction = function(f) return f end,
}
for k, v in pairs(STUB) do
  if type(v) == "function" then STUB[k] = cc(v, k)
  elseif type(v) == "table" and v ~= DUMMY then for k2, v2 in pairs(v) do if type(v2) == "function" then v[k2] = cc(v2, k2) end end end
end
local realdebug = debug
STUB.debug = setmetatable({info = function(f, what, ...)
  local nm = NAMEOF[f]
  if nm then
    local out = {}
    for c in tostring(what):gmatch(".") do
      if c == "s" then out[#out + 1] = "[C]" elseif c == "n" then out[#out + 1] = nm
      elseif c == "l" then out[#out + 1] = -1 elseif c == "a" then out[#out + 1] = 0; out[#out + 1] = true
      elseif c == "f" then out[#out + 1] = f end
    end
    return table.unpack(out)
  end
  return realdebug.info(f, what, ...)
end}, {__index = realdebug})
NAMEOF[STUB.debug.info] = 'info'
local base = getfenv(0)
setfenv(chunk, setmetatable({}, {__index = function(_, k)
  local v = STUB[k]
  if v ~= nil then return v end
  v = base[k]
  if v ~= nil then return v end
  return DUMMY
end}))

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local lut = {}
for i = 1, 64 do lut[string.byte(alphabet, i)] = i - 1 end
local pad = (b64:sub(-2) == "==" and 2) or (b64:sub(-1) == "=" and 1) or 0
local buf = buffer.create(#b64 // 4 * 3 - pad)
do
  local o = 0
  for i = 1, #b64, 4 do
    local a, b, c, d = string.byte(b64, i, i + 3)
    local v = lut[a] * 262144 + lut[b] * 4096 + (c == 61 and 0 or lut[c]) * 64 + (d == 61 and 0 or lut[d])
    buffer.writeu8(buf, o, v // 65536 % 256); o += 1
    if c ~= 61 then buffer.writeu8(buf, o, v // 256 % 256); o += 1 end
    if d ~= 61 then buffer.writeu8(buf, o, v % 256); o += 1 end
  end
end

local MAXSTEPS = 300000
local ROOT_REG_LOG = 20000
local n, lastid, seq, pcount, log = 0, nil, {}, {}, {}
local stopped = false
local ring, rn = {}, 0
local function TR(pc, op, v, x, X, Em, id)
  n += 1
  rn += 1; ring[rn % 600 + 1] = id .. ':' .. pc .. ':' .. op .. ':' .. v
  if id == 8 and pc == 9 then print('P8ARGS', n, tostring(x[23]), tostring(x[24])) end
  if id == 1 and n <= ROOT_REG_LOG and n < 20000 then
    local parts = {}
    for i = 0, 200 do
      local val = x[i]
      if type(val) == "number" then parts[#parts + 1] = i .. "=" .. tostring(val) end
    end
    log[#log + 1] = string.format("R %d %d %s", pc, op, table.concat(parts, " "))
  end
  if n > MAXSTEPS then error("trace limit") end
  if id ~= lastid then lastid = id; seq[#seq + 1] = id .. "@" .. n end
  pcount[id] = (pcount[id] or 0) + 1
end
local caps, allp = 0, {}
local entry = chunk(function(k, t) caps += 1; t.kind = k; allp[caps] = t; return caps end,
  function(f) return f end,
  function(id, G, c, q) print("INSTKEYS", id, c, q) end, TR, buf)
local ok, err = pcall(entry)
print("run ok", ok, tostring(err):sub(1, 200), "steps", n)
print(table.concat(log, "\n"))
for id, t in pairs(allp) do print("FP", id, t.kind, t.e, t.P, #t.p, #t.s, t.T) end
print("SEQ", table.concat(seq, " "):sub(1, 100000))
for id, c in pairs(pcount) do print("PCOUNT", id, c) end
