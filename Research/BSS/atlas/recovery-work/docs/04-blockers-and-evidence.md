# 4. Remaining blockers and the exact evidence needed

Each entry gives what is missing, why the repository cannot supply it, the
exact evidence that would resolve it, and how to get that evidence without
touching the V3 baseline.

## R1. The prototype tree: root plus 134 missing prototypes (B1, B5, B6)

**Missing.** Instruction streams and constants for prototypes 0–10, 12–15,
22–31, 34, 40–43, 47, 56, 72, 77–80, 84, 85, 88, 232 and most of 331–437
(`data/missing-prototypes.txt`). Also clean lifts of the 57 lifter-failure
handlers.

**Known so far** (offline boot probe, `tools/make_boot_probe.py`):

* After `vmChunk(buffer)` only the root prototype exists. Its operands are
  available:
  * 9,767 instructions;
  * opcode and register operand arrays `p`, `s`, `Y`, `J` fully decoded;
  * constant and operand arrays `Q`, `M`, `h`, `k` decoded lazily through an
    `__index` metatable (`Sl` → `Ol` → `hx`);
  * dispatch-loop selector `T = 139`, register count `P = 175`.
* Children are built when their parent's constants are decoded or a CLOSURE
  runs.

**Evidence needed, per prototype:** the arguments of every deserialiser
call `E[h](E, e,R,g,o,J,nil,Q,T,k,s,C,n,M,P)`. That means the key `h` (`3707`,
`6796`, or a native template key) and the operand arrays, plus, at each
CLOSURE, `km[0]`, `km[-2]` and the descriptor triples `km[-1]`. Those triples
are the parent→child upvalue bindings that Pass 5 lacks.

**How to obtain it** (preferred first):

1. *Offline, no Atlas code executed.* Extend the boot probe:
   * capture the arrays passed to `[3707]` / `[6796]`;
   * force the lazy constant arrays by indexing every instruction slot, so
     function-valued constants (child templates) are constructed;
   * recurse into each child the same way.

   This needs only the committed payloads and the Luau CLI. Status:
   attempted at the end of this pass, see "Probe result" below.
2. *On device, metadata only.* A separate probe copy of the VM, served from
   a different file name and never from the V3 loader's URLs, that appends
   the items above to a text file at the deserialiser call and the five
   CLOSURE sites. Not created: it could not be tested here, and the brief
   forbids pushing untested executables.
3. Either route then needs an opcode table for this build. The `Mm` numbers
   are shuffled per build and specialised, for example one GETGLOBAL per
   global. The table can be built from `[3707]`'s four dispatch loops, which
   are fully present in the payload; `[6796]` contains fused superinstructions.

## R2. Lifter template ids → interpreter keys (B6)

**Missing.** Which native template or prototype each of
`atlasVmClosureTemplates["188:174:42:31:182:187:157:154:24655"]` (and 9
others), `K_h136`, `K_Q9`, `K_h117`, `K_k166`, `K_k93`, `K_k71`, `K_h114`,
`K_h131`, `K_k101`, `K_h20` and `K_h64` refers to. Also the values of
`K_1997` (a `SliceCenter`, i.e. a `Rect`) and `K_24144`.

**Evidence needed:** the parent's constant `Q[f]` at each of those
CLOSURE instructions, which is exactly R1's per-CLOSURE record. Statically,
the useful filter is the descriptor kind pattern: a template's
cell/value usage per upvalue (`data/native-templates.csv`, column
`upvalue_usage`) must agree with the site's `ref`/`up` (cell) and `val`
(value) list. That narrows the candidates but does not decide between them;
no mapping is claimed.

## R3. Real startup pacing in the working build (Pass 5 feature A)

**Problem.** The paced payload's hook is in the boot loop and never fires
(doc 03). Startup cost is in the `[3707]` dispatch loops.

**Proposal (not applied, untested):** a new payload file, a copy of the
paced VM source with one more hook at the head of each of the four
`while true do` dispatch loops in `[3707]`. Their first statements are
`local Mm, Qm, Ym, pm = p[f]`, `local T = s[f]`, `local T, e = J[f]` and
`local Q, T = Y[f]`; each variant reads its opcode from a different array. The
hook is the
same `_G.__ATLAS_BOOT_PACING` counter and `task.wait()` every N instructions.
The loader already sets the flag around `entry(...)`, so no loader logic
change is needed. Only a new URL constant and the size/SHA constants would
change, as a new loader file, keeping the existing one.

**Evidence needed before adopting:**

* executor runs comparing time-to-UI and frame hitches with the current
  baseline;
* confirmation that yielding inside dispatch is safe for every caller.
  Instruction loops also run inside metamethods and `pcall` callbacks, where
  yielding may error. The flag window limits exposure to startup, but this
  must be observed on device.

## R4. Config-write protection in the working build (Pass 5 feature B)

**Problem.** Handler 263's write is virtualised. It cannot be patched in the
working build without R1-level understanding of its bytecode.

**Proposal (not applied, untested):** at loader level, during the startup
window (flag set → UI idle), wrap `writefile` for paths under `atlas/` and
`atlascache-*.json` so writes are deferred and the last one is flushed once
startup completes. This matches Pass 5's intent ("nothing touches disk until
the UI has fully loaded").

**Evidence needed:**

* which files Atlas writes during startup (an executor run with a logging
  `writefile` shim; file names only);
* whether Atlas reads back a file it has just written during startup. If it
  does, deferral changes behaviour.

## R5. Confirming "same build" for the reference text

Strongly supported but not proven (doc 02 §2.8). **Evidence needed:** R1's
lift of any prototype that also exists in Pass 5. Equal instruction-level
content proves identity.

## R6. Generic-for and cell-write repairs (B4, B7)

These are not blocked on evidence: the rules are established and tested.
They are deferred because applying them to Pass 5 without R1 produces code
that still cannot run, and would make Pass 5 diverge from its verified
lineage. When R1 exists, apply them to the new lift instead.

## Probe result (R1, offline route): inconclusive

Attempted at the end of this pass on a scratch copy of the probe:

* **Worked:** capturing `[3707]`'s arguments after boot gives the root's
  operand arrays. The numbers are in R1 above.
* **Indexing a lazy array at a slot outside its range** (for example
  `-2..0`) raises inside the decoder (`hx`: `readu8` with a nil offset). The
  lazy arrays are keyed by instruction index, and not every slot is valid.
* **Indexing all 4 × 9,767 instruction slots of `Q`/`M`/`h`/`k` under
  `pcall`** had not finished after 300 s and was stopped. It is unknown
  whether this was slow decoding or the decoder looping on slots that hold
  no constant.

Next attempt: index only the slots the root's opcodes actually use as
constant operands. That needs the opcode table (R1 step 3) first. Time-box
each slot and log per-slot results.
