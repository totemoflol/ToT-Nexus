#!/usr/bin/env python3
"""Generate an offline boot probe for the captured VM (Luau CLI, no Roblox).

The probe runs ONLY the deserialiser: it calls the compiled VM chunk with the
decoded buffer, exactly as atlas-loader-v3.lua does (`entry = vmChunk(buf)`),
and never calls the returned entry, so no Atlas program code executes.

An instrumented COPY of the paced VM source is written to OUT_DIR with two
counters added:
  * iterations of the `ul` boot loop (the loop the paced payload hooks), and
  * calls of the prototype-template constructor `E[h](E, ...)` per key h.
The committed payloads are only read.

Usage: python3 -I make_boot_probe.py ATLAS_DIR OUT_DIR
"""
import os
import sys

atlas, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
rec = os.path.join(atlas, "recovery")
raw = open(os.path.join(rec, "atlas-recovered-vm-paced.lua"), "rb").read().decode("latin-1")
body = raw[raw.index("\nreturn setmetatable") + 1:]

edits = [
    ("if _G.__ATLAS_BOOT_PACING then __atlasPaceCount=__atlasPaceCount+1;",
     "__C.n=__C.n+1;if _G.__ATLAS_BOOT_PACING then __C.paceChecks=__C.paceChecks+1;"
     "__atlasPaceCount=__atlasPaceCount+1;"),
    ("return 146,E[h](E,e,R,g,o,J,nil,Q,T,k,s,C,n,M,P)",
     "__C.keys[h]=(__C.keys[h] or 0)+1;return 146,E[h](E,e,R,g,o,J,nil,Q,T,k,s,C,n,M,P)"),
]
for old, new in edits:
    if body.count(old) != 1:
        raise SystemExit("instrumentation anchor not found exactly once: " + old[:40])
    body = body.replace(old, new)

stubs = "".join("local %s = { new = function(...) return { __stub = %r, ... } end }\n" % (n, n)
                for n in ("UDim2", "UDim", "Vector2", "Vector3", "Color3", "Rect"))
with open(os.path.join(out, "vm_chunk.luau"), "w", encoding="latin-1") as fh:
    fh.write("-- GENERATED instrumented copy of atlas-recovered-vm-paced.lua (probe only)\n")
    fh.write(stubs)
    fh.write("local __C = { n = 0, paceChecks = 0, keys = {} }\n")
    fh.write("return { counter = __C, chunk = function(...)\n" + body + "\nend }\n")

b64 = open(os.path.join(rec, "atlas-vm-buffer.bin.b64")).read().strip()
with open(os.path.join(out, "vm_b64.luau"), "w") as fh:
    fh.write('return "' + b64 + '"\n')

with open(os.path.join(out, "run.luau"), "w") as fh:
    fh.write(r'''
local mod = require("./vm_chunk")
local b64 = require("./vm_b64")
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local lut = {}
for i = 1, 64 do lut[string.byte(alphabet, i)] = i - 1 end
local pad = (b64:sub(-2) == "==" and 2) or (b64:sub(-1) == "=" and 1) or 0
local out = buffer.create(#b64 // 4 * 3 - pad)
local o = 0
for i = 1, #b64, 4 do
    local a, b, c, d = string.byte(b64, i, i + 3)
    local v = lut[a] * 262144 + lut[b] * 4096 + (c == 61 and 0 or lut[c]) * 64 + (d == 61 and 0 or lut[d])
    buffer.writeu8(out, o, v // 65536 % 256); o += 1
    if c ~= 61 then buffer.writeu8(out, o, v // 256 % 256); o += 1 end
    if d ~= 61 then buffer.writeu8(out, o, v % 256); o += 1 end
end
assert(buffer.len(out) == 1859437, "decoded buffer size")

-- Loader order: _G.__ATLAS_BOOT_PACING is not set until after vmChunk(buf).
assert(_G.__ATLAS_BOOT_PACING == nil)
local ok, entry = pcall(mod.chunk, out)
assert(ok, "vmChunk(buffer) failed: " .. tostring(entry))
assert(type(entry) == "function", "entry is " .. type(entry))
local C = mod.counter
local total, keys = 0, {}
for k, n in pairs(C.keys) do total += n; keys[#keys + 1] = tostring(k) .. "x" .. n end
print("PASS  vmChunk(buffer) returns the entry function (entry not called)")
print(string.format("INFO  ul boot-loop iterations: %d; pacing branch taken: %d", C.n, C.paceChecks))
print(string.format("INFO  prototype templates built during boot: %d (%s)", total, table.concat(keys, ", ")))
assert(C.paceChecks == 0, "pacing branch should be unreachable in loader order")
assert(C.keys[3707] == 1 and total == 1, "expected exactly one prototype (root, constructor [3707]) at boot")
print("PASS  in loader order the paced payload's ul hook never yields; only the root prototype is built at boot")
''')
print("boot probe written to", out)
