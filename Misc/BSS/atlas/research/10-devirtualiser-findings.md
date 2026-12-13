# 10. Devirtualiser findings (offline, work in progress)

Date: 2026-12-13. Tooling: [`../recovery-work/devirt/`](../recovery-work/devirt)
(README there has the build steps). Everything below was measured offline in the Luau CLI
against the committed payloads, which are only read. Nothing was run in Roblox or on an
executor. Evidence tags as in [README.md](README.md); `[VERIFIED - offline]` means measured
by running the captured interpreter or the lifter in the Luau CLI.

## Outcome in one paragraph

No complete deobfuscated Atlas source exists yet. What exists is a lifter that reproduces
the captured interpreter's control flow on the root prototype (850 of 850 real transitions
present in the lifted graph) and a map of the protection layer around the program. The
lift from the root only reaches the protection layer; the Atlas program sits behind it and
was not reached. The 135 missing prototypes and the 57 failing handlers are still open.

## 1. Interpreter structure `[VERIFIED - offline]`

* Entry `[3707]` contains **four dispatch loops**, chosen by a selector kept in `sm`
  (139, 186, 204, 35). Each loop reads its opcode from a different operand array
  (`p`, `s`, `J`, `Y`) and has its own opcode numbering.
* Operands per instruction: four arrays `p, s, J, Y` (one of them is the opcode in the
  current loop) and four lazy constant arrays `Q, M, k, h`, indexed by instruction number.
* One opcode leaves a loop and enters a **later** one (`sm = operand; f = operand + 1;
  break`). Switching back is not possible, so a prototype's code is split into regions
  with non-decreasing loop numbers.
* Per-loop leaf counts of the opcode trees: 160, 138, 242, 202. Most leaves are
  specialised one-liners (for example one GETGLOBAL per global name).
* 27 body shapes touch register ranges (CALL, TAILCALL, SETLIST, VARARG, FORPREP,
  FORLOOP, TFORPREP, CLOSURE, ...). They repeat in every loop with different operand
  slots. The tail text after normalising slots is identical across loops, which is how
  they were grouped.
* A prototype's closure is created by CLOSURE from three things in the parent: the
  template (`Q[f]` or equivalent), an argument table `km` with `km[0]` = slot of the
  upvalue array, `km[-1]` = descriptor triples (index, kind, extra), `km[-2]` = argument
  count. The child's keys are `km[4]` (X) and `km[5]` (Em). Descriptor kinds: 3 open cell
  of a parent register, 0 copy of a parent register, 2 forward of a parent upvalue,
  1 register-range cell.

## 2. Encryption inside the bytecode `[VERIFIED - offline]`

* **Instruction operands are encrypted in blocks and decrypted at run time** by ops that
  rewrite `p/s/J/Y` of the following instructions from a keystream seeded with the key
  `Em` (opcodes 1 and 111 in loop 0; same shapes in the others), then replace
  themselves with a no-op (141).
* **Single instructions are encrypted too**: opcodes 142 and 158 decode their own fields
  using `Em`, set `f = f - 1` and re-dispatch.
* **Constants are encrypted in the buffer** (`o[7]`, 158,353 bytes): opcodes 21 and 74
  XOR a record region in place with a key derived from `X` and the instruction operand,
  and fix up the offset table `o[4]` (`xor 88444561`). Reading a constant before this
  has run makes the interpreter's decoder (`Ol`) loop forever on garbage offsets. This is
  why the earlier attempt to force all constants never finished.
* `X` and `Em` are not constants of the prototype: they are set by `X = x[reg]` and
  `Em = x[reg]` (opcodes 134/101 in loop 0), from registers that the program computes from
  constants. Static decoding therefore needs constant propagation through registers.

## 3. Control-flow obfuscation seen in the root `[VERIFIED - offline]`

* **Flattened dispatch.** Blocks end with `r115 = N` and an indirect jump `f = r115`.
  Every statement-free instruction can be elided once the register value is known.
* **State-dependent shared tails.** For example `r29 = r21; r3 = 28435; r3 = r3 xor r29;
  f = r3`: the target depends on a state value set by the caller. Resolving this needs
  context splitting on the registers that feed jumps.
* **Opaque predicates**: chains of `r32 <= 133`, `r32 <= 66`, ... on a known constant;
  `r5 = Random:NextNumber(); r3 = r5 - r5 % 1` (always 0); integrity-style tests such as
  `X + 302036750 == 304585476` that are true only for the correct key.
* **Junk and decoys**: copies of unassigned registers at the start of the root, and
  regions that decode to garbage unless reached with the right key (the source of the
  infeasible paths a path-insensitive lift produces).

## 4. The protection layer reached from the root `[VERIFIED - offline]`

The first thing the root does, in the lifted graph and in the real trace, is protection
set-up and not Atlas:

* it builds fake debug-info tables (`source "=[C]"`, `short_src "[C]"`, `what "C"`,
  `linedefined -1`, `nparams 0`, `isvararg true`);
* it registers builtins one by one through a closure, `r28(192181248, builtin, "name")`,
  while keeping a running checksum in `r87` (`r87 = r87 xor (r1 xor K)`);
* a helper prototype (P8 in the traced run) maintains a table and compares, per builtin,
  the function itself, its `debug.info` name, `iscclosure`/`islclosure` results, source
  `"[C]"`, line `-1`, parameter count `0`, vararg `true`;
* later stages call `Random.new(...)`.

## 5. Real run versus lift `[VERIFIED - offline]`

* Real interpreter run offline with an instrumented copy of the payload
  (`devirt/capture/run_trace.luau`, stub globals): root prototype 850 steps,
  687 distinct pcs.
* Static lift of the root (`devirt/lifter`): **0 of 850** root transitions have no edge
  in the lifted graph. The lifted graph also contains edges the real run did not take, so
  it over-approximates and must be pruned.
* Lifting from the root alone reached 12 prototypes (4,492 nodes, 40 errors); the same
  real run instantiated 15.

## 6. Where it stops `[VERIFIED - offline]` unless marked

* **Hot function (756 instructions, entry pc 746, keys `3203095486` / `3615549992`).**
  It reads bytes of a buffer of the constant-pool size at pseudo-random offsets, mixes
  them with 32-bit multiplies done in 16-bit halves, and jumps on the data
  (`f = (r9 + r1) % 754`). A static lift cannot resolve those jumps. In the stub
  environment it ran 3,000,000,000 interpreter steps without finishing. `[INFERRED]` It
  is a trap entered through an error path after a check fails, not normal start-up,
  because it is reached through P3/P6 (error handling) after failed checks.
* **Environment sensitivity.** The point where the trap is entered moved with the stub
  environment: about 3,000 steps with plain dummy globals, about 75,000 after providing
  C-closure stubs and `debug.info` answers, about 98,000 after also providing
  `iscclosure`, `islclosure`, `identifyexecutor`, `newcclosure`, `isfunctionhooked`,
  `getthreadidentity`, `checkcaller` and `Random`.
* **Last observed stop.** A 1,191-instruction function (entry pc 1158, 59 registers)
  calls `Random:NextInteger` twice (55..855 and 3..997) and leaves at pc 893 with a nil
  register; the error path follows. The cause was not found. `[INFERRED]` It may need
  Roblox's exact `Random` output for a seed; this was not tested.
* An earlier offline run was contaminated by a debugging stop hook that raised an error
  inside a protected call; that run was discarded and the numbers above come from runs
  without it.

## 7. What is still missing

* Readable output: structuring (if/while/for), expression folding, local naming, upvalue
  binding from the CLOSURE descriptors, assembly of nested closures into one file.
* The Atlas program itself, the 135 missing prototypes and the 57 handlers with lifter
  failures in `original.lua.txt`.
* A way to get the real run past the 1,191-instruction function offline, or captured
  prototypes (keys and decrypted arrays) from a real run in the target environment.

## 8. Corrections to earlier notes

* [`../recovery-work/docs/04-blockers-and-evidence.md`](../recovery-work/docs/04-blockers-and-evidence.md)
  R1 describes the lazy constant arrays as hanging because of slow decoding or
  "slots that hold no constant". The measured cause is reading constants before the
  region decrypt op for them has run (section 2).
* The same document lists "an opcode table for this build" as unbuilt. The tables are
  now generated from the interpreter (`devirt/tools/transpile.py`); the 27 register-range
  shapes are implemented in `devirt/lifter/rt.luau`.
