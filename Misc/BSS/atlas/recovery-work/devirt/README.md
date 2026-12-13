# Atlas devirtualiser (work in progress, offline)

**Status: not finished. This directory does not contain a complete deobfuscated Atlas.**
It contains the tooling for one, what was measured with it, and the exact point where it
stops. Nothing here was run in Roblox or on an executor. Everything below was checked
offline in the Luau CLI against the committed payloads, which are only read.

## What it does

The captured interpreter (`recovery/atlas-recovered-vm.lua`, entry `[3707]`) is a Luraph VM
with four dispatch loops (selectors 139, 186, 204, 35). Each loop has its own shuffled
opcode numbering and its own operand-array permutation. Instead of guessing opcode
semantics, these tools read them out of the interpreter's own AST:

| Step | File | Result |
| --- | --- | --- |
| 1 | `tools/extract_ops.py` | decision trees of the four loops flattened to one statement list per opcode (256 values per loop) |
| 2 | `tools/transpile.py` | every opcode body transpiled to a Luau lifter function (`handlers.luau`, about 7,000 lines, generated). Operands become symbolic register nodes. Branches are explored on both outcomes unless the condition is a known constant. 27 body shapes that manipulate register ranges (CALL, TAILCALL, SETLIST, VARARG, FORPREP/FORLOOP, TFORPREP, CLOSURE ...) map to hand-written family functions in `lifter/rt.luau` |
| 3 | `capture/gen_capture.py` | instrumented copies of the payload: prototype constructor capture, template to prototype registration, closure instantiation keys, optional per-instruction trace |
| 4 | `lifter/lift.luau`, `lifter/rt.luau` | the lifter. See "How the lifter works" |
| 5 | `capture/run_trace.luau`, `tools/cmp_trace.py` | runs the real interpreter offline with stub globals and checks that every transition the real run took is an edge of the lifted graph |

## How the lifter works (what it had to solve)

* **Self-decrypting code.** Instruction operands are stored encrypted. Opcodes 1/111 (block
  decrypt), 142/158 (single instruction rewrite) and 21/74 (constant region decrypt) rewrite
  arrays and the constant buffer in place using keys `X` and `Em`. The lifter executes those
  handlers for real, in program order, so later instructions and constants decode correctly.
  Keys come from `km[4]`, `km[5]` of each CLOSURE site, and for the root from the
  instantiation call. They are tracked through registers as shadow constants.
* **Variant switches.** One opcode leaves a dispatch loop and enters a later one. The lifter
  tracks the variant per path.
* **Flattened control flow.** Blocks end with `r115 = N` and a jump through a register.
  Every instruction with no statements and no condition is elided and the edge is rewritten
  to its real target, using the register values known on that path.
* **State-dependent shared tails** (`f = (K xor r21)`). Registers that feed such jumps are
  added to a control set and block entries are keyed by their known values (context
  splitting), then states are joined where they merge. Contexts per pc are bounded.
* **Opaque predicates.** `x - x % 1` over `Random:NextNumber()` and comparisons of
  constants are folded with known values. The `NextNumber` result is assumed to be 0.5 for
  jump resolution only, which is correct for the floor-style predicates seen here.

## Verified

* Rebuilding from scratch: `LUAU_BIN_DIR=... STYLUA=... ./build.sh OUT check`.
* The lifter runs on the root prototype (9,767 instructions, entry pc 28). Against the real
  interpreter's trace of the root, **0 of 850 root transitions are missing from the lifted
  graph** (850 steps, 687 distinct pcs; run `build.sh OUT check`). This shows the decode,
  decryption, key tracking and dispatch elision agree with the real interpreter on every
  path the real run took. The lifted graph also has edges the real run did not take
  (it over-approximates), so it must still be pruned before use.
* Lifting from the root alone reached 12 prototypes, 4,492 nodes, 40 errors
  (`lifter/run_all.luau`). In the same session the real run instantiated 15.

## What it does not do

1. **No readable output yet.** The result is a register-level graph per prototype
   (`tools/irfmt.py` prints it as pseudo-code). There is no structuring pass (if/while/for
   recovery), no expression folding, no upvalue naming and no assembly of the nested
   closures into one Lua file.
2. **The root does not lead to the Atlas program.** Everything the lifter finds from the
   root is the protection layer: fake `debug.info`-style tables (`source "=[C]"`,
   `what "C"` ...), a registry that checks builtins through a closure (`r28(192181248, fn,
   "name")`), a running checksum in `r87`, and an integrity loop. The Atlas program is
   behind that. I could not get past it.
3. **The blocking function is data driven.** The prototype with 756 instructions and entry
   pc 746 (id 13 or 15 depending on decode order, keys `3203095486` / `3615549992`) reads
   bytes of a buffer with the size of the constant pool (158,353 bytes, `r29 = len - 48`)
   at pseudo-random offsets with 32-bit multiply/xor mixing, and it jumps on data
   (`f = (r9 + r1) % 754`), so it cannot be resolved statically. In my stub environment it
   did not finish: 3 billion interpreter steps and it was still looping. It is entered
   through the error path after a protection check fails, so I believe it is a trap and
   not part of normal start-up. That is an inference from the call chain, not proven.

## Dynamic route (the way forward, partly done)

The traps depend on the environment. Each fix to the stub environment moved the real run
further (the hot loop was entered after about 3,000 steps with plain dummy globals, after
about 75,000 with the fixes below, after about 98,000 with all of them):

* `iscclosure`, `islclosure`, `newcclosure`, `identifyexecutor`, `isfunctionhooked`,
  `getthreadidentity`, `checkcaller` must exist and be C closures;
* the checks call `debug.info(f, "s"/"n"/"l"/"a")` on builtins and on the stubs. The names
  must match (`cancel`, `create`, `pack`, `yield`, `tostring`, `info` ...). `capture/run_trace.luau`
  wraps stubs in `coroutine.wrap` (C closures) and overrides `debug.info` to answer for them;
* `Random.new(...)` with `NextInteger` / `NextNumber` is called by the protection.

Where it stops now: the function with 1,191 instructions (entry pc 1158) calls
`Random:NextInteger` twice (55..855, then 3..997) and leaves at pc 893 with a nil register,
after which the error path runs. I have not worked out why. One possibility, not tested, is
that it needs the exact numbers Roblox's `Random` produces for a seed (my stub uses
`math.random`). If the run is taken past this point, every prototype it instantiates can be
lifted with its real keys, and children are then found from CLOSURE sites. That is the
shortest path I see to the 135 missing prototypes.

## Things worth knowing

* The first numbering of prototypes depends on decode order, so ids differ between a static
  lift and a traced run. Match them by fingerprint (entry pc, register count, instruction
  count; `FP` lines of `run_trace.luau`).
* Reading `k[f]` / `Q[f]` constants before the region decrypt op for them has run can loop
  forever in the interpreter's `Ol` decoder. That is why the earlier attempt to force all
  constants never finished. The lifter reads constants only after the decrypt has run.
* `lifter/lift.luau` has a per-prototype time budget (`budget`, 8 s in `run_all.luau`).

## Reproduce

```sh
LUAU_BIN_DIR=/path/to/luau STYLUA=/path/to/stylua ./build.sh OUT_DIR check
# outputs in OUT_DIR: vm.fmt.lua, vm.ast.json, handlers.luau, vm_chunk.luau, vm_trace.luau,
#                     root.out (lifted root), trace.out (real run)
python3 tools/irfmt.py OUT_DIR/root.out 880 905      # pseudo-code for a pc range
```

Needs python3, the official Luau release (`luau`, `luau-ast`, `luau-compile`) and StyLua 2.x
(the line numbers in `tools/transpile.py` assume the output of `tools/format_vm.sh`).
