# 3. VM boot and the bytecode buffer

## 3.1 Capture header

The hosted VM source file is 232,792 bytes: a 146-byte capture header
followed by exactly 232,646 bytes of source `[VERIFIED]`. The header
(written by the capture harness, not by Luraph) reads:

```text
-- Recovered from runtime-intercepted loadstring()
-- source: /home/ubuntu/luraph-atlas-tests/atlas.lua | chunk: 232646_95513527 | bytes: 232646
```

The loader strips it by slicing from the first `return setmetatable`, so
`loadstring` receives the same bytes the original decompressor produced
`[VERIFIED]`. The source begins:

```lua
return setmetatable({[4]=buffer.copy,[13454]=function(E,s,s,s,s) …
```

## 3.2 VM source anatomy

The source is a Luraph virtual machine in the "closure table" style: one
large table mixing builtin aliases, numbered closures and named entries,
bootstrapped through a metatable — `return setmetatable({ … }, {}):ul(...)`
`[VERIFIED]`. Metrics measured directly from the source:

| Metric | Value | Interpretation |
| --- | --- | --- |
| `[N]=function` entries | 181 (index range 1..16326) | Interpreter handlers and native program closures `[INFERRED]` |
| Identifier-valued entries | 594 total (413 non-function) | Builtin aliases (`buffer.copy`, `bit32.bxor`, `bit32.lrotate`, `string.unpack`, `coroutine.close`, `UDim2.new`, …) and forwarded variable references `[VERIFIED]` |
| Named function entries | ~130 (`ul`, `vx`, `__index`, …) | Boot entry `ul`, decoder handlers such as `vx`, and a metatable `__index` hook `[VERIFIED]` |
| `while true do` loops | 228 | Dispatch and opcode-handler loops `[INFERRED]` |
| String-literal entries | 0 | No string constants in the source; they live in the bytecode buffer `[VERIFIED]` |
| Total `function` tokens | 772 | — |
| Dispatch-loadable globals | 75 unique identifiers across 194 assignments | The globals the interpreted program can resolve at runtime, including 27 executor-environment APIs `[VERIFIED]` |

Two structural findings deserve emphasis:

1. **The source is a hybrid.** Alongside the interpreter there is
   recognisable native Bee Swarm Simulator logic in plain text — for example
   a `CreatePlayerAmulets` hook check and helper identifiers such as
   `handleMondoChick`, `gummylair`, `nearestnew`, `stopMovement`
   `[VERIFIED]`. This is why the source itself references `hookfunction`
   19 times.
2. **The dispatch layer assigns globals into VM registers** through
   compiled assignments such as `x[J[f]]=gethui` and `x[s[f]]=isfolder`
   `[VERIFIED]`; this mechanism is what makes the global-resolution list in
   [05-executor-api-checklist.md](05-executor-api-checklist.md) complete
   and enumerable.

## 3.3 How the buffer enters the machine

The compiled chunk is the single statement
`return setmetatable(TBL, {}):ul(...)`. When the loader calls the chunk with
the buffer, the chunk's varargs carry the buffer into `ul` as its second
argument (after the table itself) `[VERIFIED]`. The boot entry opens as:

```lua
ul=function(E,...) local s,M,Q,Y,p,h,T,k,P,J,e=E:sl(); … while s do … end
```

`ul` initialises the machine state (`E:sl()`) and runs the dispatch loop
that interprets the buffer; it returns the entry function that the loader
then calls with the script varargs `[VERIFIED]` for the structure,
`[INFERRED]` for the precise internal state layout, which would require
dynamic tracing to characterise further.

## 3.4 Buffer contents

The 1,859,437-byte buffer is fully opaque `[VERIFIED]`:

| Measurement | Value |
| --- | --- |
| Whole-buffer entropy | 8.000 bits/byte (the maximum) |
| First / last 64 KiB entropy | 7.994 / 7.997 |
| Printable runs ≥ 6 chars | 3,108 runs totalling 20,471 bytes (~1.1% of the buffer) |
| Most repeated string | `Gp=>C\Y`, only 3 occurrences |
| URLs found | 0 |
| Top-200 reference-source string literals present | 0 / 200 |

The interpreter's decoder handlers use `bit32.bxor` with large constants,
consistent with an encrypted or scrambled bytecode encoding `[INFERRED]`.
No devirtualisation was attempted, per project instruction; the buffer is
treated strictly as an opaque payload that must be delivered intact.
