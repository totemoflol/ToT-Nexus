# 5. Executor API compatibility checklist (Delta)

The compatibility list merges two measurements: references found in the
**captured build** itself (the VM source, including its register-dispatch
assignments) and references in the **clean reference source**. Delta's
public documentation does not publish an authoritative function inventory —
searches for one returned only marketing pages — so availability is graded
by evidence: the chain as a whole executed and booted Atlas on Delta
`[VERIFIED - execution]`, which proves the environment and the APIs
exercised during boot; the remaining APIs are exercised only when specific
features run, so they carry a runtime-check advisory. No authoritative list
exists of what Delta lacks `[INFERRED]`.

Counts below are static text-reference counts (indicative, not exact
call-site counts).

| API | Captured build (refs) | Reference source (refs) | Status on Delta |
| --- | --- | --- | --- |
| getthreadidentity / setthreadidentity | 3 / 5 | 2 / 4 | Boot-verified (identity gate passed) `[VERIFIED - execution]` |
| http_request (+ httprequest) | 2 (+5) | 2 (+14) | Boot-verified (payload fetch succeeded) `[VERIFIED - execution]` |
| request (generic) | 7 | 16 | Boot-verified via the loader's fetch fallbacks `[VERIFIED - execution]` |
| game:HttpGet | 0 | 32 | Boot-verified (loader's first fetch path) `[VERIFIED - execution]` |
| loadstring | 3 | 1 | Boot-verified `[VERIFIED - execution]` |
| hookfunction | 19 | 19 | Feature-time; hook manager — runtime check advised |
| isfunctionhooked | 14 | 17 | Feature-time; hook bookkeeping — runtime check advised |
| restorefunction | 4 | 6 | Feature-time — runtime check advised |
| getconnections / firesignal | 2 / 2 | 2 / 2 | Feature-time — runtime check advised |
| fireclickdetector | 1 | 1 | Feature-time — runtime check advised |
| newcclosure / iscclosure / islclosure | 5 / 1 / 1 | 4 / 0 / 0 | Feature-time — runtime check advised |
| setclipboard | 4 | 4 | Feature-time (dashboard link copy) — runtime check advised |
| writefile / readfile / isfile / delfile | 4 / 4 / 4 / 1 | 8 / 1 / 4 / 1 | Feature-time (config save/import) — runtime check advised |
| isfolder / makefolder / listfiles | 1 / 1 / 1 | 0 / 0 / 0 | Captured build only; config folder handling — runtime check advised |
| identifyexecutor | 2 | 4 | Feature-time (dashboard stats) — runtime check advised |
| cloneref / gethui / getupvalue | 1 / 1 / 2 | 2 / 0 / 3 | Feature-time — runtime check advised |
| debug library | 4 | 2 | Feature-time — runtime check advised |
| rejoin | 0 | 2 (UI text only, 0 calls) | Not called by either build `[VERIFIED]` — no dependency |

Two environment facts complete the picture:

1. The loader aliases `http_request` to `request` when only the newer name
   exists `[VERIFIED]`, covering the most common naming difference between
   executors.
2. The captured build resolves Luau builtins directly in its table —
   `buffer.copy`, `buffer.writeu8`, `bit32.bxor`, `bit32.lrotate`,
   `string.unpack`, `table.create`, `coroutine.close`, `UDim2.new`
   `[VERIFIED]` — all Luau runtime features that Delta provides as a
   Luau-based executor.

## Dispatch-resolvable globals (complete list)

The 75 unique identifiers the VM's register dispatch can assign, measured
from the VM source `[VERIFIED]` — this is the complete set of globals the
interpreted program can resolve at runtime:

CFrame, DateTime, Em, Enum, Instance, Path2DControlPoint, Random,
RaycastParams, TweenInfo, UDim2, Vector2, Vector3, _G, cloneref, color,
coroutine, debug, delfile, desc, error, fireclickdetector, firesignal, game,
getconnections, gethui, getthreadidentity, getupvalue, gummylair,
handleMondoChick, hookfunction, http_request, httprequest, identifyexecutor,
ipairs, iscclosure, isfile, isfolder, isfunctionhooked, islclosure,
listenerName, listfiles, loadstring, makefolder, math, mob, nearestnew,
nearestoverlap, newcclosure, next, not, os, pairs, pcall, rawequal, rawlen,
readfile, require, restorefunction, scratch, setclipboard,
setthreadidentity, settings, stopMovement, string, table, task, tonumber,
tool, tostring, type, utf8, wait, warn, workspace, writefile.

Of these, 27 are executor-environment APIs (including `loadstring` and the
`debug` library, which vanilla Roblox restricts) — the rest are standard
Luau/Roblox globals and a handful of program-local helpers forwarded
through the dispatch layer.
