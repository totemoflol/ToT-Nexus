# 2. Runtime components: recovered and unrecovered

Each name Pass 5 leaves undefined is mapped to the interpreter code that
produced it. Snippets are quoted from the captured interpreter. To read them
in context, run `tools/format_vm.sh` and grep the formatted copy.
`runtime/atlas-lifter-runtime.luau` re-implements every component marked
**recovered**. `tests/test-runtime.luau` checks it against the captured
interpreter itself: the test loads the unmodified table and only cuts the
`:ul(...)` boot call.

## Summary

| Name in Pass 5 | What it is | Status | Test evidence |
| --- | --- | --- | --- |
| `U` | Interpreter local `U = E.vl`: the generic-for coroutine trampoline | **Recovered exactly** | captured `vl` == `Runtime.U` == native `for` on 5 iterator kinds |
| `__vm(E)` | Lifter marker for the interpreter table `E`; only ever passed to `U` | **Recovered** (identity) | – |
| `E` | The interpreter table (receiver of `:ul`) | **Recovered**: it is the payload table itself | test loads it |
| `coroutine.wrap(U)(__vm(E), f, s, c)` | TFORPREP | **Recovered**. The Pass 5 rendering is broken (§2.3) | broken form errors; repaired form iterates |
| `ref(x)` | CLOSURE descriptor kind 3: open cell on a parent register, shared per register | **Recovered semantics**. Not applicable to Pass 5 text as-is (doc 03, B3) | cell write-through, close, aliasing tests |
| `up(uN)` | Kind 2: forward the parent closure's own cell N | **Recovered** | forwarded-cell test |
| `val(x)` | Kind 0: copy the register value | **Recovered** | `[88]`, `[16324]` tests |
| (kind 1) | Cell over a register range, closed by copying the range | Recovered from code, not exercised by Pass 5 | – |
| `__closure(T, ups)` | CLOSURE: `km[km[0]] = ups; T(unpack(km, 1, km[-2]))` | **Recovered for native templates** (slot/argc catalogued for all 173) | all 173 instantiate; behaviour tests |
| `u1`…`u50` | Upvalue N of the **current** prototype (`G[N]`), not a shared pool | **Semantics recovered**. Bindings unrecoverable without the parents | – |
| `atlasVmClosureTemplates[...]` | 10 lifter ids for templates it could not resolve (13 sites) | **Not recovered** | – |
| `K_*` (11 used as closure templates) | Same, different lifter notation | **Not recovered** | – |
| `K_1997`, `K_24144` | Unresolved constant operands | **Not recovered** | – |
| `__untranslated`, `__badjump`, `__missing`, `__set` | Lifter failure markers | Inventoried only (no runtime meaning) | – |
| `INF` | `math.huge` | Recovered (trivial) | – |

## 2.1 `U`, `E` and `__vm`

The `[3707]` interpreter prologue aliases builtins into upvalues of the
closures it returns:

```lua
local n, g, N, C, R, u, S, d, Z, _, D, i, a, L, x, I, f, X =
  E[93], E[14], E[65], E[61], E[7], E[27], E[19], E[16], E[31], E[84], E[110], E[15], E[58], E[44], E[62], E[120], E[119], E.vl
...
local y, b, O, F, H, w, t, j, z, B, l, m, r, A, K, V, W, U = n, g, N, C, R, u, S, d, Z, _, D, i, a, L, x, I, f, X
```

So inside the interpreter `W = E[119] = coroutine.wrap` and `U = E.vl`:

```lua
vl = function(E, s, M, Q)
  local Y = E[47]          -- coroutine.yield
  Y()                      -- first resume only primes the coroutine
  for E, p in s, M, Q do
    Y(true, E, p)          -- every step yields (true, key, value)
  end
end                        -- exhaustion: wrap returns nothing -> loop exit
```

The Pass 4/5 header guesses "U resumes the VM body". That is incorrect: `U`
does not touch the VM body at all.

## 2.2 Upvalue cells

| Operation | Interpreter code |
| --- | --- |
| open cell | `{ [5] = gm, [6] = x }` (x = the frame's register array) |
| range cell | `{ [5] = gm, [4] = count, [6] = x }` |
| GETUPVAL | `x[A] = C[6][C[5]]` with `C = G[B]` |
| SETUPVAL | `C = G[B]; C[6][C[5]] = value` |
| close on RETURN | `Tm[6] = Tm; Tm[4] = x[hm]; Tm[5] = 4` for every open cell, then `return Q[f]` |

`G` is the closure's upvalue array. For native templates it is the array
placed in the middle function's parameter slot (`local M = UV[1]`). For
virtualised prototypes it is `[3707]`'s middle parameter
`return function(G, G, c, c, q, y, y)`.

## 2.3 TFORPREP / TFORLOOP and the Pass 5 rendering

The interpreter, with 4 copies in `[3707]`, one per dispatch-loop variant:

```lua
m = I
I, C, Z = { [7] = g, [8] = i, [5] = a, [6] = S, [9] = m }, s[f], W(U)  -- save outer loop state, ONE coroutine
Z(E, x[C], x[C + 1], x[C + 2])                                         -- prime it with (f, s, c)
S = Y[f]; f, i = J[f], Z                                               -- it becomes the loop iterator i
...
local m, hm, Tm = i()                                                  -- TFORLOOP
if m then x[C] = hm; x[C + 1] = Tm; f = Y[f] else f = s[f] end
```

Pass 5, for example lines 985–990:

```lua
coroutine.wrap(U)(__vm(E), scratchVal2, scratchVal3, scratchVal4)   -- coroutine #1, primed, discarded
scratchVal10 = coroutine.wrap(U)                                     -- coroutine #2
scratchVal8 = {[7] = ..., [8] = wrapFn, [5] = ..., [6] = ..., [9] = scratchVal8}
wrapFn = coroutine.wrap(U)                                           -- coroutine #3, never primed
scratchVal13, scratchVal14, scratchVal15 = wrapFn()                  -- runs vl(nil): error
```

The lifter copied the expression `W(U)` into each place it is used instead of
evaluating it once. There are 147 such sites in 30 handlers. The test
"Pass 5 TFORPREP text ... fails on first TFORLOOP" shows the error. The
correct source form is `for k, v in f, s, c do ... end`, with the `{[5..9]}`
record being the saved enclosing-loop state, which disappears in source form.

## 2.4 `u1`–`u53`: what they are

* `uN` is upvalue index N of the function it appears in. GETUPVAL reads
  `G[N]`, the closure's own array. Handler 11's `u1` (field `rares`) and
  handler 16's `u1` (fields `stop`, `fasttween`) are unrelated values. The
  "shared pool" reading in the Pass 4/5 header is incorrect [VERIFIED by the
  interpreter code and by per-handler usage in `data/upvalue-usage.csv`].
* The highest index any handler uses validly is **50** (handler 90 uses 47).
  The header's "53" has no occurrence in the code. `u59`, `u93`, `u198` and
  `u4628` each appear once in junk stores such as `u198.Connect = "Robo Party Cake"`.
  These are lifter decode errors.
* Each closure instance has its own cells. One handler prototype can be
  instantiated many times with different bindings.
* What each `uN` holds is decided by the **parent's** CLOSURE descriptor
  list. For the 304 top-level handlers the parent is one of the 135 missing
  prototypes, so the bindings themselves are unrecovered. The usage evidence
  (fields, methods, calls, writes) is recovered per handler and inlined in
  `reconstructed/atlas-pass6-annotated.lua`.

## 2.5 `__closure`, `atlasVmClosureTemplates`, `K_*`

CLOSURE in the interpreter:

```lua
local hm, Tm, km = s[f], Q[f], M[f]
local vm = km[-1]                       -- descriptor triples (index, kind, extra)
... kind 3: Jm[gm] or { [5] = gm, [6] = x } (cached in D)
... kind 0: x[gm]
... kind 2: G[gm]
... kind 1: em[gm] or { [5] = gm, [4] = vm[Pm + 3], [6] = x } (cached in d)
vm = km[0]; km[vm] = m
local m = Tm(K(km, 1, km[-2]))          -- K = unpack
km[vm] = nil; x[hm] = m
```

`Tm` comes from the prototype's constant array, which is filled by the
deserialiser call `E[h](E, ...)`. `h` is either `3707` (virtualised) or a
native template key. `tools/extract_native_templates.py` recovers `km[0]`
(slot) and `km[-2]` (argc) for every native template from its parameter list,
and `Runtime.__closure` reproduces the call. Every one of the 173 instantiates
in the test, and the behaviour tests pass against both the captured table and
the reconstructed file.

What remains unknown is the mapping from the lifter's ids (`"188:174:42:..."`,
`K_h117`, ...) to interpreter keys. The lifter derived those ids from operand
data that is not in Pass 5. Upvalue counts alone are not enough: for example,
the only 10-upvalue factory is a Heartbeat loop, while the 10-upvalue
`"188:174:..."` site is a slider-interval UI callback. Doc 04 lists what would
resolve this.

## 2.6 `atlasVmHandlers`: registration and invocation

* **Registration**: in the VM there is no handler table. Each prototype's
  template sits in its parent's constant array. The `CLOSURE` opcode
  instantiates it with cells. In Pass 5, `atlasVmHandlers[N] = function`
  records the lifter's prototype numbering [VERIFIED: no Pass 5 code reads
  the table except two closure sites for missing prototypes].
* **Invocation**: an instantiated closure is an ordinary Lua function. Atlas
  passes it to `Connect`, `task.spawn`, its task registry (`u2:Add(name, fn)`
  in handler 16), `pcall`, or calls it directly. The interpreter enters it
  through the `return function(...)` level of `[3707]` or `[6796]`.
* `atlasHandler<N>Fns.L<a>_<b>` (23 handlers) are the lifter's labels for
  basic blocks of large state-machine prototypes, not separate Atlas functions.

## 2.7 Outer initialisation and UI

The loader runs `vmChunk(buffer)`, which deserialises and builds the root, then
calls `entry(...)`. The root prototype's code is the "outer wrapper" that the
Pass 5 notes say "defines U/__vm/__closure/u1..u53". More precisely, it creates
the values that become the handlers' upvalues: settings tables, task registry,
services, UI library objects. It also performs the config load, folder setup
(`makefolder`/`listfiles`/`isfolder`) and UI parenting (`gethui`) [VERIFIED
that these globals exist only in the interpreter's opcode set; INFERRED that
the root or other missing prototypes use them]. The UI itself is built by
handler 236 and the factories it closes over, which is where Pass 5's
`atlasPaceUiBuild` hooks sit. The bridge between root and UI is therefore
exactly the part that is missing.

## 2.8 Does the clean reference source help?

Partly. `original.lua.txt` is **not** a separate clean build. It is the raw
lifter output that Pass 3–5 were derived from [VERIFIED]:

* the same 304 handler indices and the same `v1068`/`v1069` tables (renamed
  to `atlasVmHandlers`/`atlasVmClosureTemplates` in Pass 3);
* the same marker counts: 141 `__untranslated`, 86 `__badjump`, 12 `__missing`;
* every substantive string constant of the captured VM's native templates
  occurs in it: 216 shared strings. The only VM-only strings are table field
  names and `__index`.

The research note's "adjacent build" inference compared counts of
`writefile`/`readfile` in this file with counts in the captured build. The
captured-build counts are copies of specialised GETGLOBAL opcodes in the
interpreter (`writefile`, `readfile` and `isfile` occur 4 times each, once in each of `[3707]`'s four dispatch loops), not program call
counts. The globals present only in the interpreter are explained by the 135
missing prototypes. All available evidence is consistent with **the same
build** [INFERRED, strong]. Proving it would need the root and its children
lifted from this buffer.

What it does provide: the decompiled bodies of 143 factories that Pass 3
deleted (as readable cross-references for the native templates), and the
pre-rename text for every handler.
