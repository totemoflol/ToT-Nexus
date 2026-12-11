# 1. Dependency map

Evidence classes, as in `../../research/`: **[VERIFIED]** measured from file
bytes or AST, or demonstrated by a test in `tests/`. **[INFERRED]** reasoned
from evidence but not measured directly. Generated inventories are in `../data/`.
Every number below can be regenerated with `tests/run-tests.sh`.

## 1.1 Working execution chain (V3 baseline, unchanged)

```mermaid
flowchart TD
    L["atlas-loader-v3.lua<br/>_G.loading guard, identity >= 8 gate"] --> F1["fetch atlas-recovered-vm-paced.lua<br/>size + SHA-256 check, strip 146-byte header"]
    L --> F2["fetch atlas-vm-buffer.bin.b64<br/>size check, base64 decode (crypt or paced Luau)"]
    F1 --> C["loadstring(vmSource, 'Luraph')<br/>= vmChunk"]
    F2 --> B["vmBuffer (1,859,437 B)"]
    C --> BOOT["vmChunk(vmBuffer)<br/>setmetatable(T, {}):ul(buffer)"]
    B --> BOOT
    BOOT --> UL["T.ul: boot state machine<br/>4,878 loop iterations, ~17 ms in Luau CLI"]
    UL --> ROOT["T[3707](E, operands...)<br/>builds the ROOT prototype only"]
    ROOT --> ENTRY["returns entry = root closure"]
    ENTRY --> RUN["loader: _G.__ATLAS_BOOT_PACING = true<br/>entry(...)"]
    RUN --> DISPATCH["[3707] instruction dispatch loop<br/>runs Atlas: UI, config, workers"]
    DISPATCH --> LAZY["child prototypes decoded lazily<br/>CLOSURE opcode instantiates templates"]
    LAZY --> NAT["native templates T[key]<br/>(179 plain-Lua Atlas functions)"]
    LAZY --> VIRT["virtualised prototypes<br/>(constructor T[3707], also T[6796])"]
```

| Step | Fact | Class |
| --- | --- | --- |
| `ul` boot loop | Referenced once (`:ul(...)` at the end of the chunk). It returns the entry and is never re-entered | [VERIFIED] static: one reference. Probe: iteration count unchanged after return |
| Root prototype | Exactly one prototype template is built during `vmChunk(buffer)`: constructor key `3707` | [VERIFIED] `tools/make_boot_probe.py`, test section 7 |
| Child prototypes | Not built at boot. Operand tables get a metatable (`E[92](s,u)` = `setmetatable`) and are decoded on first use | Count [VERIFIED]. Mechanism [INFERRED] |
| Paced payload hook | Lives in the `ul` loop, gated on `_G.__ATLAS_BOOT_PACING`. The loader sets that flag only **after** `vmChunk(vmBuffer)` returns, so the branch is never taken | [VERIFIED] probe: `pacing branch taken: 0` in loader order |
| Effective pacing today | The loader's `yieldFrame()` between stages, plus the paced base64 fallback | [VERIFIED] loader text |

## 1.2 What the interpreter table contains

`recovery/atlas-recovered-vm.lua` is one `setmetatable({...}, {}):ul(...)`
expression with 408 table entries. `tools/extract_native_templates.py` classifies them:

| Group | Count | Role |
| --- | --- | --- |
| Native closure templates | 179 (173 with upvalues) | Atlas functions Luraph left as plain Lua. Shape: `function(E,..) return function(..UV..) local A = UV[1] ... return function(args) <Atlas code> end end end` |
| Interpreter / deserialiser functions | 137 | `ul` (boot), `sl` (initial state), `vl` (generic-for trampoline), `al`/`jl`/`w` (vararg helpers), `[3707]` (main interpreter), `[6796]` (specialised superinstruction interpreter), plus about 130 state-machine steps (`E:zl`, `E:dl`, ...) |
| Builtin aliases | 85 (68 library fields + 17 globals) | e.g. `[119]=coroutine.wrap`, `[47]=coroutine.yield`, `[110]=table.pack`, `[65]=table.move`, `[92]=setmetatable` |
| Data | 7 | tables `o` (decode keys), `bl`, `El`, `X`, `e`; `pl=buffer.create(16)`; `[45]=(0)` |

Both native and virtualised prototypes share one calling convention
**[VERIFIED for native, INFERRED for virtualised]**:

```
template = T[key](E, <15 operand values>)    -- the deserialiser's `E[h](E, e,R,g,o,J,nil,Q,T,k,s,C,n,M,P)`
closure  = template(unpack(km, 1, km[-2]))   -- CLOSURE opcode, with km[km[0]] = upvalue array
```

`[3707]` takes exactly 16 parameters, which matches the 1 + 15 arguments of the
deserialiser call. Native templates use duplicate parameter names to ignore
the arguments they do not need. Luau binds a duplicated parameter name to its
last occurrence; this was checked with the Luau CLI.

## 1.3 Pass 5 file structure

`pass5-loadspread.lua.txt` has 64,810 lines and parses with `luau-compile` [VERIFIED].

| Lines | Content | Depends on |
| --- | --- | --- |
| 1–52 | Pass 3/4/5 header | – |
| 55–95 | Pass 5 pacer: `atlasTabsBuiltSoFar`, `atlasUiOpsBuilt`, `atlasStartupComplete`, `atlasPaceUiBuild`, watcher thread | `task` only, self-contained |
| 97–476 | 29 decompiled closure factories (`atlasCloneAndParentGuiElement`, `atlasCreateBooleanOptionToggle`, ...) | Roblox API. 11 of 29 rely on cell semantics they no longer have (§1.6) |
| 478–481 | `local atlasVmHandlers = {}` and `local atlasVmClosureTemplates = {}` | Lifter constructs. The second is never populated |
| 483–64,810 | 304 `atlasVmHandlers[N] = function(...)` prototypes, indices 11–438 | Upvalues `uN`, lifter runtime names, Roblox and executor API |

There is no top-level call. Nothing invokes `atlasVmHandlers[N]` except two
`__closure(atlasVmHandlers[406|408], ...)` sites, and those two prototypes are
missing. `atlasVmHandlers` is the lifter's index of prototypes, not an Atlas
runtime registry [VERIFIED].

## 1.4 Free-name dependency classes (Pass 5)

From `../data/global-dependencies.csv` [VERIFIED]:

| Class | Names | Provider |
| --- | --- | --- |
| luau-stdlib | 20 | Luau |
| roblox-api | 17 | Roblox |
| executor-api | 19 | Executor (hookfunction, getconnections, writefile, ...) |
| lifter-runtime | 12: `U`, `E`, `__vm`, `__closure`, `ref`, `up`, `val`, `__untranslated`, `__badjump`, `__missing`, `__set`, `INF` | The Luraph interpreter, re-implemented in `runtime/` where it has defined semantics (doc 02) |
| upvalue-slot | 50 (`u1`–`u50`) | The parent prototype's cells (doc 02 §2.4) |
| lifter-constant | 13 `K_*` | Unresolved: 11 closure templates + `K_1997`, `K_24144` |
| lifter-defect | 4: `u59`, `u93`, `u198`, `u4628` | Decode errors: index outside any prototype's upvalue range, each used once in nonsense stores |
| program-global | 13: `httprequest`, `mob`, `stopMovement`, `listenerName`, `gummylair`, `handleMondoChick`, `nearestnew`, `nearestoverlap`, `desc`, `color`, `current`, `arr`, `v` | Atlas globals. The interpreter has SETGLOBAL opcodes for `httprequest`, `mob`, `removelinks` and `stopMovement`, but no Pass 5 handler assigns them, so the setters are in missing prototypes. `current`, `arr` and `v` look like lifter mis-resolutions of locals |

Globals that the captured interpreter's specialised GETGLOBAL/SETGLOBAL opcodes
reference but that never appear in Pass 5 [VERIFIED by AST diff]: `makefolder`,
`listfiles`, `isfolder`, `gethui`, `iscclosure`, `islclosure`, `rawequal`,
`rawlen`, `Random`, `Path2DControlPoint`, `tool`, `scratch`, plus writes to
`httprequest`, `mob`, `removelinks` and `stopMovement`. These belong to the
135 prototypes that were never lifted. They include the config-folder setup
(`makefolder`, `listfiles`, `isfolder`) and the UI parent (`gethui`).

## 1.5 Prototype coverage

| Status (`data/handler-inventory.csv`) | Handlers | Lines | Meaning |
| --- | --- | --- | --- |
| structurally-complete | 228 | 17,568 | No lifter-failure markers. Still needs upvalue binding to run |
| needs-tforprep-repair | 12 | 5,490 | Only defect is the broken generic-for idiom (§2.3) |
| lifter-failures | 57 | 40,722 | `__badjump` / `__missing` / badop / big-expression / stub loops. Includes the core autofarm (90, 101, 288), loot tracking, dice, RBC lists |
| stub (body not lifted) | 7 | 44 | 37, 333, 397, 423, 433, 434, 438: `while true do end` |
| **missing** | **135** of 439 | – | 0–10, 12–15, 22–31, 34, 40–43, 47, 56, 72, 77–80, 84, 85, 88, 232, most of 331–437. Includes the root prototype and the UI library bootstrap |

The handlers that carry the two Pass 5 behaviour changes are both
structurally complete: 236 (tab builder, all UI factories and the pacer call
sites) and 263 (config/cache writer with the `atlasStartupComplete` guard).

## 1.6 Closure dependency graph

`../data/closure-sites.csv` lists the 25 `__closure` sites with per-upvalue
lineage (`u1<-up(u22)` means the child's upvalue 1 is the parent's cell 22).

```mermaid
flowchart LR
    ROOT["root prototype (missing)"] -. "creates, binds u1..uN" .-> H["304 lifted handlers<br/>atlasVmHandlers[11..438]"]
    ROOT -. creates .-> M["134 other missing prototypes"]
    H -- "13 sites" --> T10["10 atlasVmClosureTemplates ids<br/>(unresolved)"]
    H -- "11 sites" --> K["11 K_* templates<br/>(unresolved)"]
    H -- "2 sites" --> P2["prototypes 406, 408<br/>(missing)"]
    H -- "direct calls" --> F29["29 decompiled factories<br/>(11 lose cell writes)"]
    F29 -. "same code as" .-> NT["native templates in the captured VM"]
    D143["143 factories deleted by Pass 3<br/>(still in original.lua.txt)"] -. "same code as" .-> NT
```

Native template ↔ decompiled factory matches (`reconstructed/atlas-native-templates.lua` headers) [VERIFIED by fingerprint]:
110 of 179 templates match one `original.lua.txt` factory with similarity
≥ 0.70. 38 of those are "one of" several identical small factories, for
example `x.BackgroundTransparency = 1`. Of the 172 factories in
`original.lua.txt`, 143 are never referenced: the lifter emitted their code
but rendered their CLOSURE sites as `K_*` or `atlasVmClosureTemplates[...]`.
Pass 3 then removed them as dead declarations. They are real Atlas functions.

## 1.7 Handler → upvalue evidence

`../data/upvalue-usage.csv` has one row per (handler, upvalue): reads, writes,
direct calls, fields read and methods called. The same evidence is inlined
above every handler in `reconstructed/atlas-pass6-annotated.lua`. Examples:

| Handler | Upvalue | Evidence | Reading |
| --- | --- | --- | --- |
| 16 (fast-tween) | u2 | methods `Cancel`, `Add`, `Get` | task registry |
| 16 | u3 | field `Heartbeat` | RunService |
| 16 | u4 | fields `autofarm`, `detected`, `convert` | settings table |
| 16 | u6 | fields `CoreStats`, `CharacterAdded` | LocalPlayer |
| 11 | u1 | field `rares` | settings table (not handler 16's u1) |

55 handlers assign to an upvalue. In the VM those writes go to the parent's
cell, so they are visible to sibling closures (doc 03, B2).
