local L = require("./lift")
local root = L.protos[1]
local inst = L.insts[1] and L.insts[1][1]
local CONTROL, BANNED = {}, {}
local ir, st, startkey
for round = 1, 16 do
  local log = function(m) if round == 16 then print(m) end end
  local newc
  ir, st, startkey, newc = L.lift(root, inst.c, inst.q, log, CONTROL, BANNED)
  local cl = {}
  for r in pairs(CONTROL) do cl[#cl + 1] = r end
  table.sort(cl)
  local nn = 0
  for _ in pairs(ir) do nn += 1 end
  local bl = {} for rr in pairs(BANNED) do bl[#bl+1]=rr end table.sort(bl)
  print("# round", round, "nodes", nn, "control", table.concat(cl, ","), "banned", table.concat(bl, ","))
  if not newc then
    L.lift(root, inst.c, inst.q, print, CONTROL, BANNED)
    break
  end
end
L.dump(1, ir, startkey)
L.dumpedges(st)
