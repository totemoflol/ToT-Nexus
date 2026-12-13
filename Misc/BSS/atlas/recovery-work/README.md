# Atlas V3: runtime reconstruction and source recovery (intermediate work)

This directory holds intermediate recovery work. **Nothing here is executed
by the V3 loader.** Every existing file outside `recovery-work/` is
unchanged: the loader, the payload URLs, the VM boot chain, the paced payload,
Pass 5 and the earlier notes. `tests/run-tests.sh` re-checks their sizes and
the paced payload's SHA-256 on every run.

## Deliverables

| # | Deliverable | Where |
| --- | --- | --- |
| 1 | Dependency map (execution chain, interpreter anatomy, Pass 5 structure, free-name classes, closure graph) | [`docs/01-dependency-map.md`](docs/01-dependency-map.md), [`data/`](data) |
| 2 | Recovered / unrecovered runtime components (`U`, `__vm`, `__closure`, `ref`, `up`, `val`, `u1..`, templates, handler registration, outer init) | [`docs/02-runtime-components.md`](docs/02-runtime-components.md) |
| 3 | Readable reconstructed source | [`reconstructed/atlas-native-templates.lua`](reconstructed/atlas-native-templates.lua): the 179 native Atlas functions from the working build, formatted and annotated.<br>[`reconstructed/atlas-pass6-annotated.lua`](reconstructed/atlas-pass6-annotated.lua): Pass 5 plus 2,142 comment lines of per-handler dependency evidence (byte-identical to Pass 5 once they are stripped) |
| 4 | Separate testable implementation | [`runtime/atlas-lifter-runtime.luau`](runtime/atlas-lifter-runtime.luau), tested by [`tests/test-runtime.luau`](tests/test-runtime.luau) against the captured interpreter |
| 5 | Compatibility report | [`docs/03-compatibility-report.md`](docs/03-compatibility-report.md) |
| 6 | Remaining blockers and exact evidence needed | [`docs/04-blockers-and-evidence.md`](docs/04-blockers-and-evidence.md) |
| 7 | **Editable source**: 124 named, documented Atlas closure factories with the lost-upvalue-write bug fixed, verified against the working build; the Pass 5 pacer as a module | [`editable/`](editable) (see its README and CHANGELOG) |
| 8 | **Integration map and harness**: per-factory integration map, Roblox/executor/Atlas-helper test doubles, native backend with the editable API, scenarios wired as the readable handlers wire them | [`editable/INTEGRATION-MAP.md`](editable/INTEGRATION-MAP.md), [`editable/INTEGRATION-STATUS.md`](editable/INTEGRATION-STATUS.md), [`harness/`](harness) |
| 9 | **Pass 5 with identified names**: the same program with 251 per-handler upvalue slots and 43 locals renamed from evidence, proven a pure renaming by AST alpha-equivalence | [`named/pass5-named.lua`](named/pass5-named.lua), [`named/README.md`](named/README.md) |
| 10 | **Devirtualiser (work in progress)**: opcode tables of the four dispatch loops extracted from the interpreter, a symbolic lifter (self-decrypting code, flattened control flow, key tracking) and an offline trace harness. Checked against the real interpreter on the root prototype; does not yet produce readable source | [`devirt/`](devirt), [`devirt/README.md`](devirt/README.md) |

## Key findings

1. **The undefined names are the lifter's notation for interpreter parts.**
   * `U` is the interpreter's generic-for trampoline `E.vl`.
   * `__vm(E)` marks the interpreter table.
   * `__closure`/`ref`/`up`/`val` are the CLOSURE opcode and its upvalue
     descriptor kinds 3, 2 and 0 over `{[5]=index,[6]=container}` cells.

   All of these are recovered and tested against the captured interpreter.
2. **`u1`… are per-prototype upvalue indices, not a shared pool.** The
   highest valid index used is 50. `u59`, `u93`, `u198` and `u4628` are decode
   errors. Their bindings come from the parent prototypes, which are missing.
3. **Pass 5 cannot run independently, and no runtime can make it.**
   * 135 of 439 prototypes are missing, including the root.
   * 57 handlers (63 % of handler code, including the autofarm core) contain
     lifter failures.
   * All 147 generic-for sites are broken as written (shown by a test).
   * 23 closure sites reference unresolved templates.
4. **11 of the 29 decompiled factories in Pass 5 silently lose upvalue-cell
   writes.** They include tab switching, option toggles and slider drag
   registration. The native templates show the correct behaviour (shown by
   a test for the slider case).
5. **`original.lua.txt` is not a separate clean build.** It is the raw lifter
   output Pass 3–5 derive from: same 304 handlers, same marker counts, and
   every native-template string occurs in it. The earlier "adjacent build"
   inference compared interpreter opcode copies with program call counts.
6. **Pass 3 deleted 143 real Atlas functions.** They were decompiled
   native-template factories the lifter never linked, so they looked dead.
   They are preserved in `original.lua.txt`, and verbatim from the working
   build in `reconstructed/atlas-native-templates.lua`.
7. **The paced payload's VM hook never fires under the V3 loader.** It is in
   the boot loop, which finishes (4,878 iterations, about 17 ms offline)
   before the loader sets `_G.__ATLAS_BOOT_PACING`. It is harmless. The
   loader-side pacing is what takes effect. Doc 04 R3 has a concrete
   proposal, not applied.

## Corrections to earlier notes (those files are left unchanged)

| Earlier statement | Correction | Source |
| --- | --- | --- |
| Pass 4/5 header: "U resumes the VM body" | `U` = `E.vl`, the generic-for coroutine trampoline | doc 02 §2.1 |
| Pass 4/5 header: "u1..u53 … shared closure-upvalue pool" | Per-prototype upvalue indices; valid range observed 1–50 | doc 02 §2.4 |
| Pass 3 notes: 214 "dead" local declarations removed | 143 of them were unlinked native-template factories (real Atlas code) | doc 01 §1.6 |
| research/07: clean reference source is a different version (file-API counts) | Counts came from interpreter opcode copies; evidence favours the same build | doc 02 §2.8 |
| research/07: no local Luau runtime | Official Luau release CLI used for parse, run and AST | `tests/run-tests.sh` |
| atlas-loader-v3.lua header: pacing spreads "the VM's central instruction-dispatch loop" | The hook is in the boot loop and is inactive in loader order | doc 03 |

## Reproducing everything

Requirements: Python 3, an official Luau release (`luau`, `luau-compile`,
`luau-ast`, from `luau-ubuntu.zip` on the Luau GitHub releases page) and,
for the reconstruction build only, StyLua.

```sh
cd Misc/BSS/atlas/recovery-work
LUAU_BIN_DIR=/path/to/luau tests/run-tests.sh          # all checks below
# regenerate the reconstruction (StyLua 2.x)
python3 -I tools/build_reconstruction.py --luau-ast /path/to/luau-ast --stylua /path/to/stylua --atlas ..
STYLUA=/path/to/stylua tools/format_vm.sh              # readable copy of the VM for reading
```

`run-tests.sh` performs these checks:

1. Baseline artefact sizes, and the paced payload's SHA-256.
2. A parse check of every Lua/Luau file with `luau-compile`.
3. Builds the interpreter table with the boot call cut off.
4. Runs 25 runtime/template tests.
5. Regenerates every `data/` file and compares it byte for byte.
6. Checks that Pass 6 strips back to Pass 5.
7. Runs the offline boot probe (deserialiser only; the Atlas entry is never
   called).

Generated scratch goes to `tests/.generated/`, which is git-ignored.

## Layout

```
docs/          the four reports
data/          generated inventories (CSV/JSON/TXT): regenerate, do not hand-edit
runtime/       recovered lifter runtime (Luau module)
reconstructed/ readable reconstruction outputs (generated)
tools/         analysis and generation scripts (Python 3, -I safe)
tests/         test runner, runtime tests, fixtures
editable/      editable Atlas source (generated from original.lua.txt + spec), docs
harness/       integration harness: test doubles, native backend, scenarios (not Atlas code)
named/         Pass 5 with evidence-identified variable names (generated)
```

## Status

* Static analysis, runtime semantics, native-template catalogue and the
  annotated reconstruction are complete and verified offline.
* **Not tested on device.** No file here is meant to be executed in Roblox.
  `runtime/` is a test harness and reference implementation, not a loader.
* Next step with the highest value: doc 04 R1, recovering the prototype tree
  from the buffer. The offline route is partly proven: the root's operand
  arrays are captured. Forcing its lazy constants did not finish within
  300 s; see the doc 04 "Probe result".
