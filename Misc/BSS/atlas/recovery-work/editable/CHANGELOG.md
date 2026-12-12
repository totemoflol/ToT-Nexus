# Editable source change log

Every change made in `recovery-work/editable/` and its supporting tools and
tests is listed here. Each entry gives the exact source, the function, the
reason, and how it was verified.

**No original input was modified.** That covers `original.lua.txt`,
`pass5-loadspread.lua.txt`, `pass5-loadspread.patch`, `notes/`,
`recovery/` (including the V3 loader and its payloads), `research/`,
`recovery-work/data/` and `recovery-work/reconstructed/`.
`tests/run-tests.sh` section 1 re-checks the loader, payload and Pass 5
sizes and the paced payload's SHA-256.

Verification commands (Luau 0.7xx official release CLI, offline):

```sh
LUAU_BIN_DIR=/path/to/luau recovery-work/tests/run-tests.sh   # sections 1-8
```

Nothing here was run in Roblox or an executor.

---

## 2026-12-12: first editable build

### E1. Pass 5 pacer extracted as a module (`atlas-ui-pacer.lua`)

* **Source:**
  * `pass5-loadspread.lua.txt` lines 53-95 (`atlasTabsBuiltSoFar`,
    `atlasUiOpsBuilt`, `atlasStartupComplete`, `atlasPaceUiBuild`, the
    watcher `task.spawn`);
  * lines 43232-43240 (the tab stagger in `atlasVmHandlers[236]`);
  * line 46332 (the config-write guard in handler 263).
* **Change:** the same logic and constants (6 ops per frame, 0.25 s stagger,
  0.2 s poll, 3 s quiet, 60 s fallback), wrapped in `Pacer.new{wait, clock}`.
  The watcher loop body is now `runWatcherStep()` so it can be driven step by
  step.
* **Reason:** this was the only fully self-contained readable code in Pass 5.
  As a module it can be reused and tested.
* **Verified:** `test-editable.luau`, "atlas-ui-pacer" tests: 2 frame yields
  per 12 ops while loading and none after; the quiet-period latch; the
  60 s fallback completes between 60 and 66 s. The pacing exists only in
  Pass 5, not in the working V3 build; the module header says so.

### E2. Factory library generated from `original.lua.txt` (`atlas-factories.lua`)

* **Source:** `original.lua.txt` lines 1-3006. That is 173 top-level
  functions: 172 closure factories and the lifter's varargs helper `v1`.
  Pass 3 had deleted 143 of the factories as dead code.
* **Change:** see E3-E6 for the specific changes.
  * 49 identical copies were merged, leaving 124 functions, using
    identifier-normalised text comparison.
  * All functions and their ~700 parameters and locals were renamed from
    `vNNN` per `factory-spec.txt`.
  * Each function got a doc header with its source line, identical copies,
    Pass 4/5 name, native template evidence and per-parameter
    `[native: cell|value]`.
  * Lookup tables: `byOriginalName` (all 173 `vNNN`) and `byPass5Name`
    (all 29 Pass 4/5 names, derived by matching code, not by hand).
* **Reason:** the guide asks for the most complete editable source that the
  readable files support. This is the largest body of complete, ordinary
  Atlas logic in the repository.
* **Verified:**
  * `--check`: the file equals a fresh build.
  * `--verify-alpha`: each of the 124 renamed functions (built without
    Cells or patches) compiles with `luau-compile -g0` to the **same bytecode**
    as its original text, which proves every rename is scope-correct.
  * The generator refuses any `vNNN` the spec does not name, and any new name
    that collides with an identifier already used in the function.

### E3. Lost upvalue writes fixed with explicit Cells (50 parameters, 32 factories)

* **Source:** the factories below in `original.lua.txt` (and their Pass 5
  copies).
* **Problem:** the decompiler turned upvalue cells that a closure shares with
  its creator into by-value parameters. Writes therefore stay local, and the
  creator and sibling closures never see them. Examples: tab switching keeps
  a stale selection, the slider registry created on demand is lost, and option
  records created on first click are dropped. This was documented in
  `docs/01` section 1.6, but no corrected source existed.
* **Change:** the listed parameters are `Cell`s (`cell.value`). The rule is
  in `README.md` section 3.
* **Verified:**
  * A native differential test: the same scenario runs against the captured
    working build's native template and must produce an identical trace.
  * A control: the decompiler's no-Cell semantics must give a **different**
    trace.
  * 27 of the 32 factories have both. The other 5 have no identified native
    counterpart; they are converted by rule (a) (the factory assigns the
    parameter) and are not behaviour-tested.

| Factory (original) | Cell parameters | Verification |
| --- | --- | --- |
| `atlasFlipSwitchControl` (v10) | `stateCell` | native [8] + control |
| `atlasCreateMultiSelectToggleSlot3` (v13) | `recordCell`, `subSelectionCell` | native [12] + control |
| `atlasRegisterSliderDragTarget` (v28) | `dragRegistryCell` | native [17] + control |
| `atlasBeginFrameDrag` (v47) | `dragRegistryCell` | native [108] + control |
| `atlasToggleCollapsibleSection` (v59) | `expandedCell` | native [55] + control |
| `atlasSwitchSelectedTab` (v88) | `currentTabContentCell`, `selectedTabButtonCell`, `selectedSecondPaneCell` | native [63] + control |
| `atlasRunProtectedTask` (v99) | `taskSequenceCell` | native [68] + control |
| `atlasCreateHoverHighlightHandler` (v109) | `selectedTabButtonCell` | native [69] + control |
| `atlasHandleDragInputChanged` (v129) | `dragRegistryCell`, `primarySizeCell`, `secondarySizeCell` | native [83] + control |
| `atlasCreateMultiSelectToggleSlot4` (v152) | `recordCell`, `subSelectionCell` | native [87] + control |
| `atlasCreateBooleanOptionToggle` (v166) | `enabledCell`, `recordCell` | rule (a) only |
| `atlasCreateHoverFadeHandler` (v180) | `selectedTabButtonCell` | native [96] + control |
| `atlasCreateValidatedFeatureToggle` (v187) | `enabledCell` | native [99] + control |
| `atlasCreateAdvancedOptionToggle` (v223) | `enabledCell`, `recordCell` | native [115] + control |
| `atlasCreateModeToggle` (v233) | `enabledCell`, `recordCell` | native [123] + control |
| `atlasBeginSecondaryResize` (v240) | `dragRegistryCell` | native [125] + control |
| `atlasBeginPrimaryResize` (v244) | `dragRegistryCell` | native [126] + control |
| `atlasHookQuestCompletionWebhook` (v276) | `taskCounterCell` | rule (a) only |
| `atlasCreateOptionFlagToggleSlot4` (v334) | `enabledCell`, `recordCell` | native [1825] + control |
| `atlasWarnFastShowerTween` (v425) | `lastWarningCell` | native [2096] + control |
| `atlasCreateModeToggleWithExtra` (v547) | `enabledCell`, `recordCell` | rule (a) only |
| `atlasCreateOptionFlagToggle` (v575) | `enabledCell`, `recordCell` | native [7000] + control |
| `atlasCreateOptionFlagToggleSlot7` (v651) | `enabledCell`, `recordCell` | native [8407] + control |
| `atlasCreateOptionFlagToggleSlot6` (v699) | `enabledCell`, `recordCell` | native [9723] + control |
| `atlasRemoveOtherPlayerCharacters` (v745) | `connectionCounterCell` | rule (a) only |
| `atlasCreateOptionFlagToggleSlot5` (v818) | `enabledCell`, `recordCell` | native [12300] + control |
| `atlasReadHiveBalloonHoneyAmount` (v828) | `balloonHoneyAmountCell` | native [12526] + control |
| `atlasWatchCharacterDeath` (v867) | `connectionCounterCell` | rule (a) only |
| `atlasCreateMultiSelectModeToggleSlot4` (v903) | `recordCell`, `subSelectionCell` | native [14006] + control |
| `atlasWarnFastCoconutTween` (v935) | `lastWarningCell` | native [14287] + control |
| `atlasSelectAmuletType` (v980) | `selectedTypeCell`, `amuletInfoCell`, `statSelectionCell` | native [15081] + control |
| `atlasWarnFastTweenToRares` (v1032) | `lastWarningCell` | native [15586] + control |

By-value factories also covered by native differentials:

* `atlasSetCoconutCrabMethod` [13706]
* `atlasSaveCoordinatePair` [85]
* `atlasCreateTextLabel` [73]

### E4. Native-template pairings corrected and pinned (`factory-spec.txt` `native` lines)

* **Source:** `recovery-work/data/factory-template-crosscheck.txt` and the
  annotations in `reconstructed/atlas-native-templates.lua` (both left
  unchanged).
* **Problem:** the earlier similarity tool paired several factories wrongly
  or not at all:
  * `atlasCreateHoverHighlightHandler` (v109) was paired with [96], which is
    the 0.96 *fade* handler; the correct template is [69] (0.93).
  * The option-toggle and multi-select families were unpaired or paired by
    shape only.
  * [8407]/[123]/[115] had been listed for `atlasCreateBooleanOptionToggle`
    (v166), but they belong to the slot-7, slot-2 and slot-5 toggles.
* **Change:** 11 pins (`native 12`, `69`, `87`, `115`, `123`, `1825`,
  `7000`, `8407`, `9723`, `12300`, `14006`) and `native none` for v166.
  Pinned headers say "pinned in spec; behaviour compared in
  tests/test-editable.luau".
* **Verified:** each pin is exercised by a passing differential test. My
  first guess swapped [87] and [14006]; the differential test failed until
  the pairing was corrected.

### E5. Spec patches (8; each must match exactly once or the build fails)

| # | Function | Change | Reason | Verified |
| --- | --- | --- | --- | --- |
| P1-P3 | `atlasCloneAndParentGuiElement` (v31), `atlasAddModalButton` (v72), `atlasCreateTextLabel` (v116) | `onUiBuild()` after the first local line of the returned closure | Carries over Pass 5's `atlasPaceUiBuild()` call sites as an opt-in hook. The default is a no-op, which matches the working build. | "UI build hook" test (default no-op, counts 3 ops when set); `atlasCreateTextLabel` still matches native [73] |
| P4 | `atlasCreateBooleanOptionToggle` (v166) | comment only: `FIXME(lifter)` above the `current` read | `current` is unresolved in every source copy and no native counterpart exists. Behaviour is unchanged (it still reads the global). | build |
| P5 | `atlasHookQuestCompletionWebhook` (v276) | the lifter's `while true do ... local alwaysTrue; do alwaysTrue = true end; if not (alwaysTrue or ...) ... continue end break end` replaced by its body | the loop always runs exactly once, and `continue` is unreachable | "patched == unpatched" test: 3 config cases, 3 events each, identical traces |
| P6 | `atlasHookHideParticles` (v523) | removed the `alwaysTrue` predicate and its unreachable `else` branch, which re-hooked CreatePlayerAmulets | the dead branch misled readers | "patched == unpatched" test: 3 cases, including "already hooked" and "filter off" |
| P7 | `atlasSelectAmuletType` (v980) | the lifter's table-driven numeric loop became `for _ = 1, #statRows do table.remove(statRows):Destroy() end` | same iteration count; the loop-state table was dead afterwards | native [15081] differential and "patched == unpatched" with 0, 1 and 5 rows |

### E6. Deliberately **not** changed (faithful to the working build)

* `atlasHookHideMarks` (v951): the pass-through calls
  `originalSpawn(originalSpawn)` and `originalAnimDestroy(originalAnimDestroy)`
  look wrong. Native template [14733] does exactly the same (`return h(h)`,
  `return T(T)`), so this is upstream Atlas behaviour and was kept. The
  function header says so.
* The state machines in `atlasHookHideTokens` (v310), `atlasHookHideDupedTokens`
  (v794) and `atlasHookHideMarks` (v951), and the lifter's `local a, b = x`
  register-reuse idiom (named `reusedArg`/`unused`), were left as recovered.
  They are behaviour-neutral, and restructuring them would need tests these
  functions do not have.

### E7. A bug I introduced and fixed during this work (kept for the record)

* `atlasRunProtectedTask` (v99): I first named `v105` `result`. That name
  collided with the lifter's inner `local ok, result = pcall(...)`, which
  turned `v105 = result` into a self-assignment, so errors were swallowed and
  returns were lost.
* **Found by** the native [68] differential test. It is now `taskResult`.
* **Prevented from now on** by two independent checks, each confirmed to
  catch this exact mutation:
  * the generator's identifier-collision guard;
  * `--verify-alpha` bytecode comparison.

### E8. Tooling and tests

* `tools/build_editable_factories.py`: the generator. It has `--check`,
  `--verify-alpha`, and `--unpatched`/`--decompiled` control builds for tests.
  It reads only readable text files and never touches the VM payload or
  buffer.
* `tests/test-editable.luau`: 80 tests.
  * 2 structure tests.
  * 45 native differential tests: 7 toggles × 3 cases, and one scenario for
    each other factory.
  * 27 no-Cell controls.
  * 3 patch-equivalence tests.
  * 1 UI hook test.
  * 2 pacer tests.
* `tests/run-tests.sh`: `editable/*.lua` was added to the parse check, and
  section 8 was added (deterministic build, bytecode alpha check, generation
  of the control builds, `test-editable.luau`). Sections 1-7 are unchanged.
