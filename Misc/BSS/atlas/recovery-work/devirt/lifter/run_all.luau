local L = require("./lift")
local protos = L.protos
local root = protos[1]
local inst = L.insts[1][1]
local done = {}
local queue = {{id = 1, X = inst.c, Em = inst.q}}
local stats = {lifted = 0, kinds = {}, errs = 0, nodes = 0, failed = 0}
local outlines = {}
local capture = {}
local function liftproto(id, X, Em)
  local p = protos[id]
  stats.kinds[p.kind] = (stats.kinds[p.kind] or 0) + 1
  if p.kind ~= 3707 then return nil end
  local CONTROL, BANNED = {}, {}
  local ir, st, sk, newc
  local errs = {}
  for round = 1, 14 do
    errs = {}
    local last = round == 14
    ir, st, sk, newc = L.lift(p, X, Em, function(m) errs[#errs + 1] = m end, CONTROL, BANNED, 8)
    if not newc then break end
  end
  return ir, st, sk, errs
end
local n = 0
while #queue > 0 and n < 2000 do
  local it = table.remove(queue, 1)
  if not done[it.id] then
    done[it.id] = true
    n += 1
    local ok, ir, st, sk, errs = pcall(liftproto, it.id, it.X, it.Em)
    if not ok then
      print("# proto " .. it.id .. " lift crashed: " .. tostring(ir))
      stats.failed += 1
    elseif ir then
      stats.lifted += 1
      local nn = 0
      for _ in pairs(ir) do nn += 1 end
      stats.nodes += nn
      stats.errs += #errs
      print("# proto " .. it.id .. " kind " .. protos[it.id].kind .. " nodes " .. nn .. " errs " .. #errs .. " children " .. #st.children .. " e=" .. protos[it.id].e .. " T=" .. protos[it.id].T)
      for i = 1, math.min(#errs, 2) do print("#   " .. errs[i]:sub(1, 200)) end
      L.dump(it.id, ir, sk)
      for _, ch in ipairs(st.children) do
        if not done[ch.id] and type(ch.id) == "number" then
          queue[#queue + 1] = {id = ch.id, X = ch.a[4], Em = ch.a[5]}
        end
      end
    else
      print("# proto " .. it.id .. " kind " .. protos[it.id].kind .. " skipped")
    end
  end
end
print("# summary lifted " .. stats.lifted .. " failed " .. stats.failed .. " nodes " .. stats.nodes .. " errs " .. stats.errs .. " protos known " .. #protos)
for k, v in pairs(stats.kinds) do print("# kind " .. tostring(k) .. " = " .. v) end
