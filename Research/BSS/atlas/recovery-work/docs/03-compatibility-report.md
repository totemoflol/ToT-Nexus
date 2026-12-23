# 3. Compatibility report: why Pass 5 cannot run independently

**Verdict.** Pass 5 is the lifted text of 304 of Atlas's 439+ prototypes.
Defining `U`, `__vm`, `__closure`, `ref`, `up` and `val` is necessary but far
from sufficient. Even with a perfect runtime (which `runtime/` now provides
for the parts that have defined semantics), there is nothing to run: the root
prototype is missing, no handler is ever instantiated, and most of the
autofarm core has lifter failures. A standalone script built from Pass 5
would either do nothing or silently diverge from the working build. None was
produced.

The blockers are ordered by how fundamental they are. "Fixable here" means
the information needed is already in this repository.

| # | Blocker | Scope | Evidence | Fixable here? |
| --- | --- | --- | --- | --- |
| B1 | **Root prototype and 134 others missing** | 135 of 439 indices, incl. 0–10 and most of 331–437 | `data/missing-prototypes.txt`; boot probe builds exactly one prototype (root, `[3707]`); interpreter-only globals `makefolder`, `listfiles`, `isfolder`, `gethui`, SETGLOBAL `httprequest`/`mob`/`removelinks`/`stopMovement` | **No**. Needs a lift of the buffer (doc 04) |
| B2 | **Handlers are not closures** | all 304 | Pass 5 refers to upvalues as free globals `uN`. The VM creates one closure per CLOSURE execution, each with its own cell array. A single function object cannot carry per-instance cells. 55 handlers also assign to upvalues, and those writes must reach the parent's cell | Mechanically yes (rewrite each handler into `function(UV) return function(...) end end` with `uN` → `UV[N][6][UV[N][5]]`). But without B1 there is no `UV` to pass |
| B3 | **`ref()` of a lifted local cannot alias** | 22 `ref` sites | In the VM `ref` is a cell on a frame register, and the parent keeps reading and writing that register. In Pass 5 the register is a Lua local, so `ref(x)` receives x's value. Aliasing needs the local itself boxed | Yes, per site, by AST rewrite. Not done: every one of the 22 `ref` sites is inside a closure whose target is unresolved or missing (B6) |
| B4 | **Generic-for idiom broken as written** | 147 sites in 30 handlers | Test: the Pass 5 text errors on the first `wrapFn()`; one primed coroutine works | Yes. Rewrite to `for k, v in f, s, c do`, or keep the idiom and use `Runtime.forPrep`. Not applied, to keep Pass 5 byte-stable and because the 30 handlers still depend on B1/B2 |
| B5 | **Lifter failures** | 57 handlers, 40,722 lines (63 % of handler code); 7 stub handlers | 86 `__badjump`, 12 `__missing`, 2 `badop`, 1 `err:big expression`, 20 empty `while true do end`; includes 90 (master autofarm), 101 (main autofarm), 288 (loot tracker) | **No**. The lifted code for those blocks does not exist |
| B6 | **Unresolved closure templates and constants** | 23 closure sites (10 `atlasVmClosureTemplates` ids, 11 `K_*`, prototypes 406/408) + `K_1997`, `K_24144` | `data/closure-sites.csv` | Partly. Candidates exist among the native templates, but no evidence-backed mapping from the lifter ids |
| B7 | **Decompiled factories lose upvalue-cell writes** | 11 of 29 factories in Pass 5 (38 of 172 in `original.lua.txt`) | `data/factory-cell-writes.txt`, `data/factory-template-crosscheck.txt`; test: native `[7454]` creates the slider registry in the parent's cell, while `atlasRegisterSliderTarget` drops it | Yes. The native templates are the correct versions (`reconstructed/atlas-native-templates.lua`) |
| B8 | **Opaque-predicate junk** | 138 `__untranslated("junk")` | Mostly in branches guarded by impossible comparisons such as `if scratchVal5 ~= Vector3.new(121, 31, 241)` | Not a runtime blocker if the guards hold, but unverifiable without B1 |

## What independent execution would need, in order

1. A complete lift of the buffer, including the root (B1, B5, B6). That is
   the precondition for everything below.
2. Closure-aware emission: handlers as cell-parameterised factories, plus
   boxed locals for `ref` sites (B2, B3).
3. Generic-for repair (B4) and replacement of decompiled factories by the
   native templates or by cell-correct decompilations (B7).
4. Then Pass 5's two behaviour changes can be carried over, since both sit in
   structurally complete handlers (236, 263).
5. Executor testing against the V3 baseline, side by side.

## Compatibility with the V3 baseline

* Nothing in this work changes the loader, the payload URLs, the VM boot
  chain or the paced payload. `tests/run-tests.sh` checks their sizes and the
  paced payload's SHA-256 against the values hard-coded in
  `atlas-loader-v3.lua` on every run.
* The startup-pacing hook in `atlas-recovered-vm-paced.lua` is **inert under
  the V3 loader**. It sits in the `ul` boot loop and is gated on
  `_G.__ATLAS_BOOT_PACING`, but the loader sets that flag only after
  `vmChunk(vmBuffer)` has returned, and `ul` is never re-entered (boot probe:
  `pacing branch taken: 0`). It is harmless, which is consistent with the
  user-confirmed working baseline. Atlas's own startup work (UI build,
  config) runs in the `[3707]` dispatch loops, which are not paced. The
  pacing that does take effect is in the loader: `yieldFrame()` between
  stages and the chunked base64 fallback. Doc 04 gives a concrete, untested
  proposal; it was not applied because it changes an executable payload that
  can only be tested on device.
* Pass 5's UI pacing (`atlasPaceUiBuild`) and config-write protection
  (handler 263) are preserved byte-for-byte in
  `reconstructed/atlas-pass6-annotated.lua`. They cannot take effect in the
  working build until the VM-side equivalents exist (doc 04, R3/R4).
