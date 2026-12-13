local RT = require("./rt")
local HANDLERS = require("./handlers")(RT)
local chunk = require("./vm_chunk")
local b64 = require("./vm_b64")
local node, isnode = RT.node, RT.isnode

------------------------------------------------ decode buffer
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local lut = {}
for i = 1, 64 do lut[string.byte(alphabet, i)] = i - 1 end
local pad = (b64:sub(-2) == "==" and 2) or (b64:sub(-1) == "=" and 1) or 0
local out = buffer.create(#b64 // 4 * 3 - pad)
do
  local o = 0
  for i = 1, #b64, 4 do
    local a, b, c, d = string.byte(b64, i, i + 3)
    local v = lut[a] * 262144 + lut[b] * 4096 + (c == 61 and 0 or lut[c]) * 64 + (d == 61 and 0 or lut[d])
    buffer.writeu8(out, o, v // 65536 % 256); o += 1
    if c ~= 61 then buffer.writeu8(out, o, v // 256 % 256); o += 1 end
    if d ~= 61 then buffer.writeu8(out, o, v % 256); o += 1 end
  end
end

------------------------------------------------ capture
local protos, TEMPL, NATIVE, insts = {}, {}, {}, {}
local lastid
local function CAP(kind, t) protos[#protos + 1] = t; t.kind = kind; t.id = #protos; lastid = #protos; return #protos end
local function REGT(fn, h)
  if lastid then TEMPL[fn] = lastid; protos[lastid].tpl = fn; lastid = nil else NATIVE[fn] = h end
  return fn
end
local function INST(id, G, c, q) insts[id] = insts[id] or {}; table.insert(insts[id], {c = c, q = q}) end
local entry = chunk(CAP, REGT, INST, out)
print("# captured", #protos, "entry", type(entry))
local root = protos[1]
local realE = root.E

------------------------------------------------ json
local function esc(s)
  return '"' .. s:gsub('[%c"\\\128-\255]', function(c)
    local b = string.byte(c)
    if c == '"' then return '\\"' elseif c == '\\' then return '\\\\' end
    return string.format("\\u%04x", b)
  end) .. '"'
end
local ser
local function serlist(t, n)
  local r = {}
  for i = 1, n do r[i] = ser(t[i]) end
  return "[" .. table.concat(r, ",") .. "]"
end
function ser(v, depth)
  depth = depth or 0
  local t = type(v)
  if v == nil then return "null" end
  if t == "number" then
    if v ~= v then return '{"k":"num","v":"nan"}' end
    if v == math.huge then return '{"k":"num","v":"inf"}' end
    if v == -math.huge then return '{"k":"num","v":"-inf"}' end
    if v == math.floor(v) and math.abs(v) < 2^53 then return string.format("%d", v) end
    return string.format("%.17g", v)
  end
  if t == "boolean" then return tostring(v) end
  if t == "string" then return esc(v) end
  if t == "function" then
    if TEMPL[v] then return '{"k":"proto","id":' .. TEMPL[v] .. '}' end
    if NATIVE[v] then return '{"k":"native","key":' .. tostring(NATIVE[v]) .. '}' end
    return '{"k":"fn"}'
  end
  if getmetatable(v) == RT.BI then return '{"k":"bi","name":' .. esc(v.name) .. '}' end
  if isnode(v) then
    local parts = {'"k":' .. esc(v.k)}
    for key, val in pairs(v) do
      if key ~= "k" and key ~= "kn" and key ~= "kv" and key ~= "val" then
        local s
        if key == "args" or key == "vals" then s = serlist(val, val.n or #val)
        elseif key == "items" then s = serlist(val, #val)
        else s = ser(val, depth + 1) end
        parts[#parts + 1] = esc(tostring(key)) .. ":" .. s
      end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  if t == "table" then
    if depth > 6 then return '{"k":"deep"}' end
    local n = 0
    for k in pairs(v) do if type(k) == "number" and k > n and k == math.floor(k) then n = k end end
    if n > 0 and n < 1000 then return '{"k":"list","v":' .. serlist(v, n) .. '}' end
    return '{"k":"table"}'
  end
  return '{"k":"unk","t":' .. esc(t) .. '}'
end
RT.ser = ser

------------------------------------------------ lifter
local VARIANT_OF_SM = {[139] = 0, [186] = 1, [204] = 2, [35] = 3}
local SEL = {[0] = "p", [1] = "s", [2] = "J", [3] = "Y"}

local Eproxy = setmetatable({}, {__index = function(_, k)
  if type(k) == "number" and RT.NAMES[k] then
    return setmetatable({name = RT.NAMES[k], fn = realE[k]}, RT.BI)
  end
  return realE[k]
end})
local Gproxy = setmetatable({}, {__index = function(_, n) return node("upcell", {n = n}) end})

local function newstate(proto, X, Em)
  local st = {
    p = proto.p, s = proto.s, J = proto.J, Y = proto.Y, Q = proto.Q, M = proto.M, k = proto.k, h = proto.h,
    o = proto.o, E = Eproxy, G = Gproxy, X = X, Em = Em, x = {}, out = {}, I = nil,
    C = 0, Z = 0, n = 0, N = 0, L = 0, P = 0, R = 0, u = 0, S = 0, _ = 0, a = 0, g = 0, i = nil,
    xr = nil, hooks = {},
  }
  return st
end

local TEMPS = {"C", "Z", "n", "N", "L", "P", "R", "u", "S", "_", "a", "g", "i", "I", "X", "Em"}
local function snapshot(st)
  local s = {x = table.clone(st.x)}
  for _, k in ipairs(TEMPS) do s[k] = st[k] end
  return s
end
local function restore(st, s)
  st.x = table.clone(s.x)
  for _, k in ipairs(TEMPS) do st[k] = s[k] end
end

-- run one instruction; returns list of leaves (each with end-state snapshot)
local function runinstr(st, pc, variant)
  local op = st[SEL[variant]][pc]
  if type(op) ~= "number" or op < 0 or op > 255 or op ~= math.floor(op) then
    return nil, "bad opcode " .. tostring(op)
  end
  local h = HANDLERS[variant][op]
  if not h then return nil, "no handler for op " .. op end
  local snap = snapshot(st)
  local pre = {}
  local leaves = {}
  local guard = 0
  while true do
    guard += 1
    if guard > 64 then return nil, "branch explosion" end
    restore(st, snap)
    RT.EX.pre = pre; RT.EX.idx = 0; RT.EX.conds = {}
    st.out = {}; st.brk = false; st.ret = false; st.f = pc
    local ok, err = pcall(h, st)
    if not ok then return nil, "handler error op " .. op .. ": " .. tostring(err) end
    local conds = {}
    for i = 1, RT.EX.idx do conds[i] = RT.EX.conds[i] end
    local leaf = {op = op, conds = conds, stmts = st.out}
    if isnode(st.f) and st.f.kn then st.f = st.f.kv end
    if type(st.f) ~= "number" and not st.ret then
      return nil, "non-numeric pc after op " .. op .. " f=" .. tostring(isnode(st.f) and (ser(st.f) .. " kn=" .. tostring(st.f.kn) .. " kv=" .. tostring(st.f.kv) .. " val=" .. ser(st.f.val)) or type(st.f))
    end
    if st.ret then leaf.ret = true
    elseif st.brk then
      leaf.nextv = VARIANT_OF_SM[st.sm]; leaf.next = st.f
      if not leaf.nextv then return nil, "bad variant switch " .. tostring(st.sm) end
    else leaf.next = st.f + 1 end
    leaf.snap = snapshot(st)
    leaves[#leaves + 1] = leaf
    if st.edges and leaf.next then st.edges[pc .. ">" .. leaf.next] = variant end
    local nchoice = RT.EX.idx
    while nchoice > 0 and pre[nchoice] == false do pre[nchoice] = nil; nchoice -= 1 end
    if nchoice == 0 then break end
    pre[nchoice] = false
    for i = nchoice + 1, #pre do pre[i] = nil end
  end
  return leaves
end

local function joinsnap(a, b, cand)
  local changed = false
  local x = {}
  for i, n in pairs(a.x) do
    local m = b.x[i]
    if m == n then x[i] = n
    elseif m and n.kn and m.kn and n.kv == m.kv then x[i] = n
    else
      if n.kn then changed = true end
      if n.kn and m and m.kn then cand[i] = true end
      local p = node("reg", {n = i}); p.val = n.val
      x[i] = p
    end
  end
  local j = {x = x}
  for _, k in ipairs(TEMPS) do
    if a[k] == b[k] then j[k] = a[k]
    else
      if a[k] ~= nil then changed = true end
      j[k] = nil
    end
  end
  return j, changed
end

-- registers that an unresolved expression depends on
local function unknownroots(v, acc, depth)
  depth = depth or 0
  if depth > 60 or not isnode(v) then return end
  if v.kn then return end
  if v.k == "reg" then
    if v.val == nil then acc[v.n] = true
    elseif isnode(v.val) then
      if v.val.k == "reg" and v.val.n == v.n and v.val.val == nil then acc[v.n] = true
      else unknownroots(v.val, acc, depth + 1) end
    end
    return
  end
  if v.k == "bin" then unknownroots(v.a, acc, depth + 1); unknownroots(v.b, acc, depth + 1); return end
  if v.k == "call" then
    for i = 1, v.args.n or #v.args do unknownroots(v.args[i], acc, depth + 1) end
    return
  end
  if v.k == "not" or v.k == "unm" then unknownroots(v.a, acc, depth + 1) end
end

local CTXLIMIT = 40
local function lift(proto, X, Em, log, CONTROL, BANNED, budget)
  local deadline = os.clock() + (budget or 15)
  local st = newstate(proto, X, Em)
  st.hooks.template = function(tpl, a, args)
    local id = TEMPL[tpl]
    if id then
      st.children[#st.children + 1] = {id = id, a = a}
      return id
    end
    if NATIVE[tpl] then return "native:" .. tostring(NATIVE[tpl]) end
    return "unknown"
  end
  st.children = {}
  st.edges = {}
  local ir = {}            -- key -> {pc, v, ctx, leaves}
  local parent = {}
  local entry = {}
  local queued = {}
  local steps = 0
  local newcontrol = false
  local cand = {}
  local ctlist = {}
  for r in pairs(CONTROL) do ctlist[#ctlist + 1] = r end
  table.sort(ctlist)
  local function ctxof(snap)
    if #ctlist == 0 then return "" end
    local parts = {}
    for i, r in ipairs(ctlist) do
      local n = snap.x[r]
      if n and n.kn then parts[i] = tostring(n.kv) else parts[i] = "?" end
    end
    return table.concat(parts, ",")
  end
  local function addcontrol(f)
    local acc = {}
    unknownroots(f, acc)
    for r in pairs(acc) do
      if not CONTROL[r] and not BANNED[r] then CONTROL[r] = true; newcontrol = true end
    end
  end
  local function runchain(pc, v, snap, from)
    local trail = tostring(from)
    local visited = {}
    while true do
      local vk = pc * 8 + v
      if visited[vk] then log("# pure cycle at pc " .. pc); return nil end
      visited[vk] = true
      steps += 1
      if steps > 3000000 or (steps % 64 == 0 and os.clock() > deadline) then log("# step/time limit"); return nil end
      restore(st, snap)
      local leaves, err
      local tries = 0
      while true do
        tries += 1
        leaves, err = runinstr(st, pc, v)
        if not leaves then break end
        local selfloop = false
        for _, leaf in ipairs(leaves) do
          if leaf.next == pc and (leaf.nextv or v) == v and #leaf.stmts == 0 then selfloop = true; snap = leaf.snap end
        end
        if selfloop and tries < 8 then restore(st, snap) else break end
      end
      if not leaves then
        if err:find("non%-numeric pc") and st.f ~= nil then addcontrol(st.f) end
        local anc, k = {}, st.curkey
        while k and #anc < 60 do anc[#anc + 1] = k:match("^(%d+)"); k = parent[k] end
        log("# err pc " .. pc .. " v" .. v .. ": " .. err .. " trail " .. trail .. " anc " .. table.concat(anc, "<"))
        return nil, err
      end
      local pure = false
      if #leaves == 1 then
        local l = leaves[1]
        if #l.stmts == 0 and #l.conds == 0 and not l.ret and l.next then pure = true end
      end
      if pure then
        local l = leaves[1]
        trail = trail .. ">" .. pc
        pc, v, snap = l.next, l.nextv or v, l.snap
      else
        local key = pc .. ":" .. v .. ":" .. ctxof(snap)
        local old = entry[key]
        if not old then
          parent[key] = st.curkey; entry[key] = snap; queued[key] = {pc = pc, v = v, key = key}
        else
          local joined, changed = joinsnap(old, snap, cand)
          if changed then entry[key] = joined; queued[key] = {pc = pc, v = v, key = key} end
        end
        return key
      end
    end
  end
  local startkey = runchain(proto.e, VARIANT_OF_SM[proto.T] or 0, snapshot(st), 0)
  while true do
    local bk, bi
    for key, it in pairs(queued) do
      if not bi or it.pc < bi.pc or (it.pc == bi.pc and key < bk) then bk, bi = key, it end
    end
    if not bi then break end
    queued[bk] = nil
    local pc, v = bi.pc, bi.v
    restore(st, entry[bk])
    st.curkey = bk
    local snap = entry[bk]
    local leaves, err
    local tries = 0
    while true do
      tries += 1
      leaves, err = runinstr(st, pc, v)
      if not leaves then break end
      local selfloop = false
      for _, leaf in ipairs(leaves) do
        if leaf.next == pc and (leaf.nextv or v) == v and #leaf.stmts == 0 then selfloop = true; snap = leaf.snap end
      end
      if selfloop and tries < 8 then restore(st, snap) else break end
    end
    steps += 1
    if steps > 3000000 or (steps % 64 == 0 and os.clock() > deadline) then log("# step/time limit"); break end
    if not leaves then
      ir[bk] = {pc = pc, v = v, key = bk, err = err}
      log("# err pc " .. pc .. " v" .. v .. ": " .. err)
    else
      ir[bk] = {pc = pc, v = v, key = bk, leaves = leaves, X = entry[bk].X, Em = entry[bk].Em, known = (function() local t = {} for r, nd in pairs(entry[bk].x) do if nd.kn and type(nd.kv) == "number" then t[r] = nd.kv end end return t end)()}
      for _, leaf in ipairs(leaves) do
        if leaf.next then leaf.nextkey = runchain(leaf.next, leaf.nextv or v, leaf.snap, pc) end
      end
    end
  end
  for r in pairs(cand) do
    if not CONTROL[r] and not BANNED[r] then CONTROL[r] = true; newcontrol = true end
  end
  -- context explosion check
  local perpc = {}
  for k, e in pairs(ir) do
    perpc[e.pc] = perpc[e.pc] or {}
    table.insert(perpc[e.pc], k)
  end
  for pc, ks in pairs(perpc) do
    if #ks > CTXLIMIT then
      -- ban control registers whose values vary at this pc
      for _, r in ipairs(ctlist) do
        local vals, nvals = {}, 0
        for _, k in ipairs(ks) do
          local sn = entry[k]
          local nd = sn and sn.x[r]
          local val = nd and nd.kn and tostring(nd.kv) or "?"
          if not vals[val] then vals[val] = true; nvals += 1 end
        end
        if nvals > 4 then BANNED[r] = true; CONTROL[r] = nil; newcontrol = true end
      end
    end
  end
  return ir, st, startkey, newcontrol
end

local function dumpedges(st)
  local t = {}
  for k, v in pairs(st.edges) do t[#t + 1] = k .. ":" .. v end
  print("#EDGES " .. table.concat(t, " "))
end
local function dumpir(pid, ir, startkey)
  local keys = {}
  for k in pairs(ir) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    local pa, pb = ir[a].pc, ir[b].pc
    if pa ~= pb then return pa < pb end
    return a < b
  end)
  local id = {}
  for i, k in ipairs(keys) do id[k] = i end
  print('{"proto":' .. pid .. ',"n":' .. #keys .. ',"start":' .. tostring(id[startkey]) .. '}')
  for _, k in ipairs(keys) do
    local e = ir[k]
    if e.err then
      print('{"id":' .. id[k] .. ',"pc":' .. e.pc .. ',"v":' .. e.v .. ',"err":' .. esc(e.err) .. '}')
    else
      local ls = {}
      for _, leaf in ipairs(e.leaves) do
        local cs = {}
        for i, c in ipairs(leaf.conds) do cs[i] = '{"e":' .. ser(c.e) .. ',"v":' .. tostring(c.v) .. '}' end
        local ss = {}
        for i, s in ipairs(leaf.stmts) do
          local parts = {}
          for key, val in pairs(s) do
            if key == "vals" then parts[#parts + 1] = '"vals":' .. serlist(val, val.n or #val)
            else parts[#parts + 1] = esc(key) .. ":" .. ser(val) end
          end
          ss[i] = "{" .. table.concat(parts, ",") .. "}"
        end
        local nk = leaf.nextkey and id[leaf.nextkey]
        ls[#ls + 1] = '{"op":' .. leaf.op .. ',"conds":[' .. table.concat(cs, ",") .. '],"stmts":[' .. table.concat(ss, ",") .. ']'
          .. (leaf.next and (',"nextpc":' .. leaf.next) or "") .. (nk and (',"next":' .. nk) or "")
          .. (leaf.ret and ',"ret":true' or "") .. '}'
      end
      local kn = {}
      if e.known then for r, val in pairs(e.known) do kn[#kn + 1] = '"' .. r .. '":' .. ser(val) end end
      print('{"id":' .. id[k] .. ',"pc":' .. e.pc .. ',"v":' .. e.v .. ',"known":{' .. table.concat(kn, ",") .. '},"X":' .. tostring(e.X) .. ',"Em":' .. tostring(e.Em) .. ',"leaves":[' .. table.concat(ls, ",") .. ']}')
    end
  end
end

return {RT = RT, protos = protos, insts = insts, lift = lift, dump = dumpir, dumpedges = dumpedges, TEMPL = TEMPL, NATIVE = NATIVE, ser = ser}
