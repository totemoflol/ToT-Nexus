-- lifter runtime: symbolic registers, path exploration, family handlers
local RT = {}
local SYM, BI = {}, {}
local function isnode(v) return getmetatable(v) == SYM end
local function node(k, t) t.k = k; return setmetatable(t, SYM) end
RT.node, RT.isnode, RT.SYM, RT.BI = node, isnode, SYM, BI

local CALLID = 0
local function nextid() CALLID += 1; return CALLID end

local NAMES = {[4]="buffer.copy",[27]="bit32.bxor",[50]="buffer.writei16",[52]="coroutine.close",[59]="buffer.fromstring",[124]="assert",[39]="bit32.lrotate",[32]="buffer.create",[101]="buffer.readi8",[112]="rawget",[76]="buffer.tostring",[80]="string.gmatch",[111]="string.format",[61]="bit32.rshift",[93]="table.create",[64]="buffer.readi16",[105]="pcall",[19]="buffer.readu8",[31]="buffer.readu32",[15]="select",[82]="buffer.readf64",[81]="xpcall",[3]="tostring",[14]="next",[106]="buffer.writef32",[77]="coroutine.resume",[65]="table.move",[11]="string.gsub",[121]="buffer.fill",[43]="error",[116]="buffer.readbits",[36]="table.concat",[119]="coroutine.wrap",[21]="rawset",[26]="string.pack",[109]="coroutine.running",[5]="typeof",[110]="table.pack",[40]="buffer.readi32",[34]="string.sub",[23]="string.find",[86]="bit32.countlz",[38]="coroutine.create",[117]="vector.create",[49]="getmetatable",[25]="string.rep",[72]="coroutine.status",[97]="string.char",[90]="bit32.countrz",[35]="tonumber",[47]="coroutine.yield",[62]="unpack",[30]="buffer.readu16",[51]="table.insert",[67]="buffer.writebits",[0]="buffer.writeu16",[53]="buffer.writei32",[37]="buffer.writestring",[7]="bit32.band",[92]="setmetatable",[118]="table.clear",[70]="coroutine.isyieldable",[66]="ipairs",[9]="buffer.writei8",[94]="buffer.readstring",[95]="buffer.len",[41]="buffer.writef64",[104]="bit32.rrotate",[16]="buffer.writeu32",[84]="buffer.writeu8",[114]="buffer.readf32",[120]="bit32.bnot",[57]="pairs",[58]="bit32.lshift",[10]="string.byte",[24]="string.match",[103]="string.unpack",[44]="bit32.bor",[6]="type"}
RT.NAMES = NAMES

local function mkbi(name, fn) return setmetatable({name = name, fn = fn}, BI) end

local function anynode(...)
  for i = 1, select("#", ...) do if isnode((select(i, ...))) then return true end end
  return false
end

----------------------------------------------------------------- values
local function KV(v)
  if isnode(v) then
    if v.kn then return v.kv, true end
    return nil, false
  end
  return v, true
end
RT.KV = KV

local OPS = {
  add = function(a, b) return a + b end, sub = function(a, b) return a - b end,
  mul = function(a, b) return a * b end, div = function(a, b) return a / b end,
  idiv = function(a, b) return a // b end, mod = function(a, b) return a % b end,
  pow = function(a, b) return a ^ b end, concat = function(a, b) return a .. b end,
  eq = function(a, b) return a == b end, ne = function(a, b) return a ~= b end,
  lt = function(a, b) return a < b end, le = function(a, b) return a <= b end,
  gt = function(a, b) return a > b end, ge = function(a, b) return a >= b end,
}
function RT.BIN(op, a, b)
  if not isnode(a) and not isnode(b) then return OPS[op](a, b) end
  local r = node("bin", {op = op, a = a, b = b})
  local va, ka = KV(a); local vb, kb = KV(b)
  if ka and kb then
    local ok, res = pcall(OPS[op], va, vb)
    if ok then r.kn = true; r.kv = res end
  end
  return r
end
function RT.NOT(v)
  if not isnode(v) then return not v end
  local r = node("not", {a = v})
  if v.kn then r.kn = true; r.kv = not v.kv end
  return r
end
function RT.UNM(v)
  if not isnode(v) then return -v end
  local r = node("unm", {a = v})
  if v.kn then r.kn = true; r.kv = -v.kv end
  return r
end
function RT.LEN(v)
  if not isnode(v) then return #v end
  return node("len", {a = v})
end
function RT.IDX(base, key)
  if isnode(base) or isnode(key) then return node("idx", {a = base, b = key}) end
  return base[key]
end
function RT.GLOBAL(name) return node("global", {name = name}) end

----------------------------------------------------------------- branching
local EX = {pre = {}, idx = 0, conds = {}}
RT.EX = EX
function RT.TRUTH(v)
  if not isnode(v) then return v ~= nil and v ~= false end
  if v.kn then return v.kv ~= nil and v.kv ~= false end
  EX.idx += 1
  local i = EX.idx
  local d = EX.pre[i]
  if d == nil then d = true; EX.pre[i] = true end
  EX.conds[i] = {e = v, v = d}
  return d
end
function RT.IFELSE(c, a, b) if c then return a() else return b() end end
function RT.AND(a, fb) if RT.TRUTH(a) then return fb() else return a end end
function RT.OR(a, fb) if RT.TRUTH(a) then return a else return fb() end end

----------------------------------------------------------------- emission
local function emit(st, s) st.out[#st.out + 1] = s end
RT.emit = emit

function RT.RD(st, i)
  local r = st.x[i]
  if not r then r = node("reg", {n = i}); st.x[i] = r end
  return r
end
local function setreg(st, i, v)
  local r = node("reg", {n = i})
  r.val = v
  if v ~= nil then
    local val, k = KV(v)
    if k then r.kn = true; r.kv = val end
  end
  st.x[i] = r
end
function RT.WR(st, i, v)
  emit(st, {t = "set", dst = i, e = v})
  setreg(st, i, v)
end
function RT.SETIDX(st, obj, key, val)
  if isnode(obj) or isnode(key) then emit(st, {t = "setidx", obj = obj, key = key, e = val}); return end
  if isnode(val) then error("symbolic write into raw table") end
  obj[key] = val
end
function RT.DEREF(c)
  if isnode(c) and c.k == "upcell" then return node("up", {n = c.n}) end
  return c[6][c[5]]
end
function RT.SETDEREF(st, c, val)
  if isnode(c) and c.k == "upcell" then emit(st, {t = "setup", n = c.n, e = val}); return end
  c[6][c[5]] = val
end
function RT.KEY(v)
  if isnode(v) then
    if v.kn then return v.kv end
    error("unknown key register " .. tostring(v.k) .. " n=" .. tostring(v.n) .. " op=" .. tostring(v.op) .. " a=" .. tostring(v.a and v.a.k) .. " b=" .. tostring(v.b and v.b.k))
  end
  return v
end
function RT.SETGLOBAL(st, name, val) emit(st, {t = "setglobal", name = name, e = val}) end
function RT.RET(st, ...)
  local n = select("#", ...)
  emit(st, {t = "ret", vals = table.pack(...), n = n})
  st.ret = true
end
function RT.TABLE(items) return node("tbl", {items = items}) end
RT.VARARGS = node("varargs", {})
RT.VARARGTBL = node("varargtbl", {})

local TFORITER = setmetatable({}, {__call = function() return 0 end})
RT.TFORITER = TFORITER
function RT.CALL(fn, ...)
  local n = select("#", ...)
  if getmetatable(fn) == BI then
    if not anynode(...) then return fn.fn(...) end
    return node("call", {f = node("bi", {name = fn.name}), args = table.pack(...), id = nextid()})
  end
  if fn == TFORITER then
    return node("tforv", {i = 1}), node("tforv", {i = 2}), node("tforv", {i = 3})
  end
  if isnode(fn) then
    local c = node("call", {f = fn, args = table.pack(...), id = nextid()})
    local fv = fn.k == "reg" and fn.val or fn
    if isnode(fv) and fv.k == "idx" and fv.b == "NextNumber" then c.kn = true; c.kv = 0.5 end
    return c
  end
  return fn(...)
end
function RT.CALLM(obj, name, ...)
  if isnode(obj) then return node("callm", {obj = obj, name = name, args = table.pack(...), id = nextid()}) end
  return obj[name](obj, ...)
end
function RT.EMITCALL(st, v)
  if isnode(v) and (v.k == "call" or v.k == "callm") then emit(st, {t = "callstmt", e = v}) end
end
function RT.RESULT(c, i)
  if isnode(c) then return node("res", {call = c, i = i}) end
  if i == 1 then return c end
  return nil
end

----------------------------------------------------------------- helper functions (single letters)
local HF = {}
RT.HF = HF
local function bitfn(letter, name, fn)
  HF[letter] = function(...)
    if anynode(...) then
      local r = node("call", {f = node("bi", {name = name}), args = table.pack(...), id = nextid()})
      local vals, allk = {}, true
      local n = select("#", ...)
      for i = 1, n do
        local v, k = KV((select(i, ...)))
        if not k then allk = false break end
        vals[i] = v
      end
      if allk then
        local ok, res = pcall(fn, table.unpack(vals, 1, n))
        if ok then r.kn = true; r.kv = res end
      end
      return r
    end
    return fn(...)
  end
end
bitfn("w", "bit32.bxor", bit32.bxor); bitfn("H", "bit32.band", bit32.band)
bitfn("F", "bit32.rshift", bit32.rshift); bitfn("r", "bit32.lshift", bit32.lshift)
bitfn("A", "bit32.bor", bit32.bor); bitfn("V", "bit32.bnot", bit32.bnot)
HF.t = buffer.readu8; HF.j = buffer.writeu32; HF.z = buffer.readu32; HF.B = buffer.writeu8
HF.b = next; HF.y = table.create; HF.O = table.move; HF.m = select; HF.W = coroutine.wrap
HF.l = function(v)
  if isnode(v) then return node("pack", {e = v}) end
  return table.pack(v)
end
HF.K = function(v, i, j)
  if isnode(v) then return node("expand", {e = v}) end
  return table.unpack(v, i, j)
end
HF.U = function() end

----------------------------------------------------------------- families
local FAM = {}
RT.FAM = FAM
local function regs(st, a, b)
  local t = {}
  for i = a, b do t[#t + 1] = RT.RD(st, i) end
  return t
end
local function defregs(st, a, b) for i = a, b do setreg(st, i, nil) end end
local function callnode(f, args, tail)
  local t = {}
  for i = 1, #args do t[i] = args[i] end
  if tail then t[#t + 1] = tail end
  return node("call", {f = f, args = {n = #t, table.unpack(t)}, id = nextid()})
end
local function deliver(st, call, base, nres)
  if nres == 0 then emit(st, {t = "callstmt", e = call}); return end
  if nres == 1 then RT.WR(st, base, call); return end
  emit(st, {t = "setmulti", dst = base, nres = nres, e = call})
  defregs(st, base, base + nres - 1)
end
function FAM.SETLIST(st)
  emit(st, {t = "setlist", tbl = st.N, vals = regs(st, st.C + 1, st.C + st.Z), start = st.n + 1})
end
function FAM.SETLIST_OPEN(st)
  local L = st.C + st.Z
  emit(st, {t = "setlist", tbl = st.N, vals = regs(st, st.C + 1, L - 1), start = st.n + 1,
            tail = node("expand", {e = RT.RD(st, L)})})
end
function FAM.VARARG_OPEN(st)
  emit(st, {t = "vararg", dst = st.n, count = st.C - 1, open = true})
  defregs(st, st.n, st.n + st.C - 1)
end
function FAM.VARARG_FIXED(st, count)
  emit(st, {t = "vararg", dst = st.Z, count = count, open = false})
  defregs(st, st.Z, st.Z + count - 1)
end
function FAM.CALL_OPEN(st)
  local L = st.C + st.Z
  local call = callnode(RT.RD(st, st.C), regs(st, st.C + 1, L - 1), node("expand", {e = RT.RD(st, L)}))
  deliver(st, call, st.C, st.n)
end
function FAM.CALL_FIXED(st)
  local call = callnode(RT.RD(st, st.C), regs(st, st.C + 1, st.C + st.Z))
  deliver(st, call, st.C, st.n)
end
function FAM.TAILCALL_FIXED(st)
  local call = callnode(RT.RD(st, st.C), regs(st, st.C + 1, st.n))
  emit(st, {t = "ret", vals = {n = 1, call}, n = 1, tail = true})
  st.ret = true
end
function FAM.TAILCALL_OPEN(st)
  local n = st.C + st.Z
  local call = callnode(RT.RD(st, st.C), regs(st, st.C + 1, n - 1), node("expand", {e = RT.RD(st, n)}))
  emit(st, {t = "ret", vals = {n = 1, call}, n = 1, tail = true})
  st.ret = true
end
function FAM.CALL_MULTIRES(st)
  local call = callnode(RT.RD(st, st.C), regs(st, st.C + 1, st.C + st.Z))
  RT.WR(st, st.C, node("pack", {e = call}))
end
function FAM.CALL_OPEN_MULTIRES(st)
  local N = st.C + st.Z
  local call = callnode(RT.RD(st, st.C), regs(st, st.C + 1, N - 1), node("expand", {e = RT.RD(st, N)}))
  RT.WR(st, st.C, node("pack", {e = call}))
end
function FAM.PACKREGS(st, dst)
  RT.WR(st, dst, node("tbl", {items = regs(st, st.C, st.Z)}))
end
function FAM.GETREGS(st, dst) RT.WR(st, dst, node("envtable", {})) end
function FAM.FORPREP(st, base, target)
  emit(st, {t = "forprep", base = base, jump = target})
  st.f = target
end
function FAM.FORLOOP(st, var, t1, t2)
  local c = node("forcond", {})
  if RT.TRUTH(c) then
    RT.WR(st, var, node("forvar", {}))
    st.f = t1
  else
    st.f = t2
  end
end
function FAM.TFORPREP(st, base, nv, target)
  emit(st, {t = "tforprep", base = base, nv = nv, jump = target})
  st.i = TFORITER
  st.f = target
end
function FAM.CLOSURE(st, dst, tpl, args)
  local desc = {}
  local d = args[-1]
  if d then
    for i = 1, #d, 3 do desc[#desc + 1] = {d[i], d[i + 1], d[i + 2]} end
  end
  local a = {}
  for i = 1, args[-2] or 0 do if i ~= args[0] then a[i] = args[i] end end
  local pid = st.hooks.template(tpl, a, args)
  local n = node("closure", {proto = pid, desc = desc, args = a, slot = args[0]})
  RT.WR(st, dst, n)
end

return RT
