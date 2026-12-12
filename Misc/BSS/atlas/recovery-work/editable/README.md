# Atlas editable source

This folder holds the **editable Atlas Lua** that the repository's readable
files support. It follows `../../AI-WORK-GUIDE.md`. It is a maintained
library of real Atlas functions with tests. It is **not** a standalone
script that runs Atlas: that is not possible from the readable files in
this repository. The section "What is missing" below gives the reasons.

| File | What it is |
| --- | --- |
| `atlas-factories.lua` | 124 Atlas closure factories (all 172 decompiled factories plus the lifter's varargs helper, with identical copies merged), with descriptive names, doc headers, explicit shared-state Cells (51 parameters in 33 factories) and 10 documented patches. Generated, see "Editing" below. |
| `atlas-ui-pacer.lua` | The Pass 5 startup pacer (frame pacing, tab stagger, load-complete latch used by the config-write guard) as a standalone, testable module. |
| `factory-spec.txt` | The names, Cell parameters, native-template pins and patches the generator applies. This is where the manual work is recorded. |
| `CHANGELOG.md` | One entry per change: source file, function, reason and verification. |
| `INTEGRATION-MAP.md` | Generated per-factory map: purpose, parameters and how each is used, shared Cells, globals, readable callers, independence level, verification and what is missing. |
| `factory-manifest.lua` | The same facts as a Lua table, used by the tests and the harness. Generated. |
| `INTEGRATION-STATUS.md` | What is editable, what runs independently, what is incomplete, and the exact missing source vs missing dependencies vs test limits. |

The integration harness (`../harness/`) wires these factories together
with Roblox, executor and Atlas-helper test doubles, as the readable lifted
handlers wire them. It also exposes the captured build's native templates
with the same API (`native-backend.lua`).

Tests, run by `../tests/run-tests.sh`:

* `../tests/test-editable.luau` (80 tests, section 8);
* `test-generic-differential.luau` (105), `test-integration.luau` (18) and
  `test-unpaired.luau` (12), all in section 9.

## 1. Inspected files and their classification

`main` was at `4a7516d` ("Add focused guide for editable Atlas source
maintenance") when this work started.

| File | Class | Notes |
| --- | --- | --- |
| `original.lua.txt` lines 1-3006 | **readable, incomplete** | 173 decompiled top-level functions (172 closure factories and the varargs helper `v1`). Plain Lua with no lifter runtime names. Pass 3 deleted 143 of them. This is the source of `atlas-factories.lua`. |
| `original.lua.txt` lines 3007-end | generated (lifter output) | 304 `v1068[N]` VM prototypes. They need `U`, `__closure`, `ref`/`up`/`val` and `u1..u50` from missing parent prototypes. |
| `pass5-loadspread.lua.txt` lines 53-95 | **readable and self-contained** | Pacer, watcher and latch. This is the source of `atlas-ui-pacer.lua`. |
| `pass5-loadspread.lua.txt` lines 97-476 | readable, incomplete, with defects | 29 of the factories above, renamed. 11 of them lose writes to shared upvalues (see section 3). The `atlas-factories.lua` versions are the corrected ones. |
| `pass5-loadspread.lua.txt` lines 478-end | generated (lifter output) | The same 304 prototypes, renamed. 228 have no lifter markers, but none can run without their missing parents. |
| `pass5-loadspread.patch` | reference | Diff from Pass 4 to Pass 5 (the pacer and the config guard). |
| `notes/pass3..5-notes.txt` | diagnostic/reference | Pass manifests. Some statements are corrected in `../README.md`. |
| `recovery-work/reconstructed/atlas-native-templates.lua` | runtime payload (readable form) | 179 native templates from the working build, still in the obfuscator's state-machine form. Used **only as the behavioural reference** in differential tests and as doc-header evidence. It was not rewritten. |
| `recovery-work/reconstructed/atlas-pass6-annotated.lua` | generated/annotated | Pass 5 with comments added. |
| `recovery-work/runtime/atlas-lifter-runtime.luau` | readable and self-contained (test harness) | CLOSURE and upvalue semantics. The differential tests use it. |
| `recovery-work/docs/`, `recovery-work/data/`, `research/` | diagnostic/reference | |
| `recovery/atlas-loader-v3.lua` | readable and self-contained (loader) | The working V3 path. **Unchanged.** |
| `recovery/atlas-recovered-vm*.lua`, `atlas-vm-buffer.bin.b64` | runtime payload | Interpreter and bytecode. Not inspected beyond what the existing tests already do. |
| `recovery/atlas-obfuscated-original.lua.txt` | runtime payload (protected original) | Not used. |

## 2. Best editable candidate and what is missing

The best editable candidate is the factory section of `original.lua.txt`.
It is the only large body of Atlas logic that is ordinary Lua, complete per
function, and checkable against the working build. Its decompiled Pass 5
copies are the same code with defects. `atlas-factories.lua` is that
candidate after cleanup.

It is a library, not a program. The factories return closures such as UI
callbacks, trackers, hooks and worker loops. **The code that calls them is
not available as readable source:**

* **Callers.** These are the root prototype and 134 other missing prototypes
  (`../data/missing-prototypes.txt`). They include the UI library bootstrap,
  window and tab construction, config load and save, and the code that
  creates every object the factories receive.
* **Objects the factories expect** (built by those callers):
  * UI templates with `ha`, `label` and `button` clones.
  * A task manager with `Add`, `Get`, `Cancel` and `task`.
  * A notifier with `Notify`.
  * A hook registry with `list`, `LocalFX`, `TokenSpawn`, `StationSpawn`,
    `DupedToken*` and `ClientCall`.
  * The `config`/`runtimeFlags` tables (`vars`, `autofarm`, `combat`,
    `webhook`, `toys`, ...) and the tracker sets (`tokens`, `marks`,
    `avoid`, ...).
* **Program globals set by missing code:** `stopMovement` and `removelinks`.
  The interpreter has SETGLOBAL opcodes for them, but no readable prototype
  assigns them.
* **Unresolved lifter name:** `current` in `atlasCreateBooleanOptionToggle`
  (marked `FIXME(lifter)`).
* **Environment:** Roblox (`game`, `workspace`, `Enum`, `TweenInfo`,
  `UDim2`, `Vector2`, `Color3`, `Instance`, `UserSettings`, `task`) and
  executor functions (`hookfunction`, `isfunctionhooked`, `restorefunction`,
  `newcclosure`, `setthreadidentity`, `getthreadidentity`, `setclipboard`).

The only way to recover the missing callers would be to decode the
protected bytecode (`../docs/04` R1/R2), which is outside the guide's scope.
That route was **not** attempted. The V3 loader stays the way to run Atlas.

## 3. The Cell rule (the main correctness fix)

In the working build, a closure and the function that created it share
captured locals through upvalue cells. The decompiler turned each factory's
captured variables into ordinary parameters. A closure that assigns such a
variable therefore changes only its own copy, and the caller never sees the
write. Examples:

* tab switching keeps a stale "current tab";
* a slider registry created on demand is lost;
* an option record created on first click is not stored.

In `atlas-factories.lua` such a parameter is a `Cell`
(`Factories.Cell.new(v)`, read and written as `cell.value`). A parameter is a
Cell when:

* (a) the factory assigns to it (29 unique factories, which are 38 of the
  172 copies; 46 parameters), or
* (b) the native template reads it as a cell and it is scalar state that the
  caller keeps changing. There are 4 parameters: the selected tab button
  read by both hover handlers, the switch state read by
  `atlasFlipSwitchControl`, and the drag registry read by
  `atlasHandleDragInputChanged`.

The native build also holds some tables, services and libraries in cells.
Those stay plain parameters, and their doc header shows
`[native: cell]`. If a caller replaces such an object (rather than mutating
it), it must create the closure again.

**Evidence** (`../tests/test-editable.luau`):

* 45 differential tests drive an editable factory and its native template
  from the captured working build through the same scenario on fresh mocks.
  They cover 27 of the Cell-carrying factories plus samples of by-value
  ones. The traces must be identical. Of the 33 Cell factories, 28 have a
  native counterpart, and all 28 are also in the generic differential
  (`../tests/test-generic-differential.luau`). Five have none; they follow
  the same rule, and CHANGELOG lists them.
* 27 control tests run the same scenarios against a no-Cell build (the
  decompiler's semantics, as in Pass 5). Each must **diverge** from the
  working build, which proves the scenarios exercise the shared state.

## 4. Using it

```lua
local Factories = require(path.to.atlas-factories)
local Cell = Factories.Cell

-- shared state owned by the caller (one Cell per captured variable)
local currentContent = Cell.new(homeContent)
local selectedButton = Cell.new(homeButton)
local secondPane = Cell.new(nil)

button.MouseButton1Click:Connect(Factories.atlasSwitchSelectedTab(
    currentContent, selectedButton, button, secondPane, TweenService,
    content, container, splitView, hasSecondPane, secondPaneFrame))

-- optional: restore Pass 5's startup frame pacing
local pacer = require(path.to.atlas-ui-pacer).new()
pacer.startWatcher()
Factories.setUiBuildHook(pacer.pace)
```

Old names still work: `Factories.byOriginalName.v88` and
`Factories.byPass5Name.atlasSwitchSelectedTab` both resolve to the same
function.

## 5. Editing

`atlas-factories.lua` is generated so that every rename and every patch can
be traced to the input text:

```sh
python3 -I ../tools/build_editable_factories.py --atlas ../..          # rebuild
python3 -I ../tools/build_editable_factories.py --atlas ../.. --check  # verify
```

The build fails in three cases: a `vNNN` that the spec does not name, a patch
that does not match exactly once, or spec and source that are out of order.
For a rename or a small fix, edit `factory-spec.txt` and rebuild. For larger
hand edits, edit `atlas-factories.lua` directly, remove the `--check` line
from `run-tests.sh` section 8, and record the change in `CHANGELOG.md`. The
differential tests keep working either way.

## 6. What was and was not tested

* **Tested offline** with the Luau CLI (official release) in this
  repository's test runner:
  * parse checks;
  * a deterministic build;
  * a bytecode check that proves all 124 renames are scope-correct;
  * 80 behaviour tests against the captured working build's native
    templates, run on mocks;
  * a generic recording differential of all 98 factories that have a
    native counterpart, with controls;
  * 12 integration scenarios, each run on editable, native and mixed
    backends;
  * 12 behaviour tests for factories without a native counterpart;
  * patch-equivalence tests;
  * pacer tests.

  All earlier recovery checks still pass, and the baseline artefacts were
  checked unchanged by size and SHA.
* **Not tested:** anything in Roblox or an executor. Seven factories have
  no behavioural reference at all: six game-module hooks and
  `atlasRunMainLoop` (see `INTEGRATION-STATUS.md`). The hook factories
  were only exercised with mock `hookfunction`/`require`.
