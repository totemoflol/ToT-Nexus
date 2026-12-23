# 1. Restoration chain: working state

## 1.1 The verified end-to-end chain

The restored chain runs in four stages:

1. **Guards** — the `_G.loading` single-load guard and the
   `getthreadidentity() >= 8` executor identity check with a `SetCore`
   notification fallback.
2. **Payload acquisition** (the only replaced stage) — HTTP fetch of the two
   captured artefacts from GitHub raw, strip of the 146-byte capture header,
   size asserts, base64 decode, `buffer.fromstring`.
3. **VM boot** — `loadstring(src, "Luraph")`, type assert, `ret = f(buf)`.
4. **Atlas execution** — `return ret(...)`, starting Atlas.

| Stage | Restored implementation | Verification |
| --- | --- | --- |
| 1. Guards | `_G.loading` guard; `getthreadidentity >= 8` check with `SetCore` notification fallback | Guards copied verbatim from the original wrapper text `[VERIFIED]` |
| 2. Payload acquisition | HTTP fetch of two payloads from GitHub raw; header strip; size asserts; base64 decode; `buffer.fromstring` | Payload hashes and sizes byte-identical, local vs remote `[VERIFIED]` |
| 3. VM boot | `loadstring(src, "Luraph")`; `ret = f(buf)` | Invocation tail matches the original wrapper tail `:j()(...)` `[VERIFIED]`; successful Delta execution `[VERIFIED - execution]` |
| 4. Atlas execution | `return ret(...)` | User-confirmed successful load on Delta `[VERIFIED - execution]` |

Every size assertion in the loader matches the sizes hardcoded in the
original wrapper's own decompressor state machine (`232646` and `1859437`)
`[VERIFIED]`.

## 1.2 Original wrapper vs restored loader

The original obfuscated wrapper ends with the invocation tail below,
extracted verbatim from the end of the obfuscated file `[VERIFIED]`. It
builds a wrapper table of builtin aliases and embedded streams, then calls
its decompressor `j` as a method on that table, and calls the result with
the script varargs:

```lua
-- …,[100]=buffer.writeu32,[29]=pcall,x={…},[89]=buffer.readu32,
-- [54]=buffer.tostring,[88]=loadstring,[122]=buffer.readu8,
-- [71]=table.move,[8]=table.pack},{}):j()(...)
```

Inside `j`, the state machine's final stage (state 17) slices the
232,646-byte source and the 1,859,437-byte buffer, performs
`pcall(loadstring, src, "Luraph", nil)`, asserts the result with the
`"Luraph Decompression Error"` message, and returns `chunk(buffer)` — the
compiled chunk called with the captured buffer `[VERIFIED]` (read directly
from the wrapper text).

The restored VM source mirrors the identical structure — its own chunk is
also a `setmetatable` table whose boot entry `ul` is invoked through the
chunk varargs:

```lua
return setmetatable({ [4]=buffer.copy, [13454]=function(E,s,s,s,s) … }, {}):ul(...)
```

The loader therefore reproduces the original two-step invocation exactly:
it calls the chunk with the buffer (the equivalent of the wrapper's
`chunk(buffer)` inside `j`), then calls the returned entry with the script
varargs (the equivalent of the wrapper's `:j()(...)` tail). The only
replaced stage is the decompression itself, whose outputs are the two
captured payloads `[VERIFIED]`.

## 1.3 Payload integrity register

All four files in the remote payload host were downloaded and compared
byte-for-byte with the local capture set during this analysis; both payload
files match exactly `[VERIFIED]`. The base64 file decodes to the exact bytes
of the captured binary buffer, and the VM source contains exactly 232,646
bytes after its 146-byte capture header, matching the size the wrapper's
decompressor slices.

| File | Bytes | SHA-256 | Status |
| --- | --- | --- | --- |
| atlas-loader.lua (baseline) | 4,830 | `0be6e0faac3cbfb54531555f70301f6ef984349d2fd376970bb922c03abe364e` | Preserved; dev copy identical `[VERIFIED]` |
| atlas-recovered-vm.lua | 232,792 | `1a013cb2f740d0fa545a7699b1f88f36535e8e937329b00f9713f20aa358fcc1` | Local = remote `[VERIFIED]` |
| atlas-vm-buffer.bin.b64 | 2,479,252 | `31927b869ce5bc07e01064d49d87488ed0e7d968453527762b9ea89407fad75` | Local = remote; decodes to .bin `[VERIFIED]` |
| atlas-vm-buffer.bin (decoded) | 1,859,437 | `d0d5ef978112ed5a1cf9c8fe397e29076b86e6c5503d682184eab39ef32a9a28` | Matches recovery README record `[VERIFIED]` |
| atlas-obfuscated-original.lua.txt | 2,414,879 | `b51caf53b5172140dcfd3136617002c08649670b18877b1489619f965b808310` | Local = remote; recovery README hash mismatch — see [07](07-limitations-open-questions.md) `[VERIFIED]` |
| original-main.lua.txt (reference) | 2,299,654 | `f6f7802a6094d2f976cf5e8493f4cd713188db65f707ca4dc1d7c79fcdf87802` | Analysis baseline for the program map `[VERIFIED]` |

## 1.4 Minimal reproduction structure

Exactly three files are required to reproduce the successful execution
`[VERIFIED]`. Every other file in the capture set is analysis material, a
duplicate, or unrelated — removing any of them does not affect
reproduction `[VERIFIED]`:

```text
Client (Delta on Android)
  atlas-loader.lua                                  4,830 B   restored loader (executed directly)

Remote host (GitHub: totemoflol/ToT-Nexus, branch atlas-glm-inputs)
  Research/BSS/atlas/recovery/atlas-recovered-vm.lua    232,792 B
  Research/BSS/atlas/recovery/atlas-vm-buffer.bin.b64  2,479,252 B
```

The loader itself is kept client-side and is not hosted here; its hash is
registered in §1.3 so any copy can be verified against it.

Classification of the remaining files:

| File | Class | Notes |
| --- | --- | --- |
| atlas-vm-buffer.bin (local) | Redundant duplicate | Byte-identical decode of the hosted base64 file `[VERIFIED]`; only the base64 form is hosted |
| atlas-obfuscated-original.lua.txt | Provenance reference | The original Luraph-protected wrapper; not used at runtime; README hash mismatch (see [07](07-limitations-open-questions.md)) |
| wrapper-code-part.txt | Redundant excerpt | 2,881-byte excerpt of the obfuscated original, confirmed a verbatim substring `[VERIFIED]`; regenerable at any time |
| original-main.lua.txt | Analysis reference | Clean decompiled source of the Atlas program family, 67,705 lines; adjacent but not identical version of the captured build `[INFERRED]`; basis of [04](04-atlas-component-map.md) |
| hive-monitor-obf.txt | Unrelated | A different Luraph-obfuscated script (Discord webhook monitor); no reference to Atlas `[VERIFIED]` |
| inputs/README.md | Documentation | Describes the capture set; content matches the hosted recovery README `[VERIFIED]`, except the stale obfuscated-original hash |

## 1.5 Re-verification

Any future change to the chain inputs is detectable by re-hashing: a
`sha256sum` of the hosted payloads must match the register in §1.3, and the
two loader size constants (232646 / 1859437) additionally guard against
corruption at load time. A mismatch in any payload hash or the loader hash
means the baseline guarantee no longer holds.
