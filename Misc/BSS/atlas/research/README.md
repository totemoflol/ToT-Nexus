# Atlas restoration research

Phase 2 verification and analysis of the working restoration chain for
**Atlas** — a Luraph-protected Bee Swarm Simulator tool by chris12089 —
running on the **Roblox Delta** executor (Android).

- Phase 1 restored the original Luraph wrapper's execution flow with a
  minimal client-side loader and executed the chain on Delta successfully
  (user-confirmed).
- Phase 2 (this folder) verifies and documents that chain **without
  modifying it**: the baseline loader is preserved byte-for-byte
  (SHA-256 `0be6e0fa…e364e`, see the register in
  [01-restoration-chain.md](01-restoration-chain.md)), and every
  conclusion is tagged by evidence class.

## Evidence classes

| Tag | Meaning |
| --- | --- |
| `[VERIFIED]` | Measured directly from file bytes (hashes, counts, substrings) or read verbatim from code text |
| `[VERIFIED - execution]` | Rests on the user-confirmed successful Delta run of the Phase 1 chain |
| `[INFERRED]` | Reasoned conclusion that was not directly measured |

## Documents

| File | Subject |
| --- | --- |
| [01-restoration-chain.md](01-restoration-chain.md) | Verified chain, payload integrity register, minimal reproduction structure |
| [02-execution-flow.md](02-execution-flow.md) | Four-phase execution flow (diagram) and loader stage map |
| [03-vm-boot-and-buffer.md](03-vm-boot-and-buffer.md) | VM source anatomy, boot mechanics, bytecode buffer analysis |
| [04-atlas-component-map.md](04-atlas-component-map.md) | Chain components, Atlas program components, endpoints, `_G` interface |
| [05-executor-api-checklist.md](05-executor-api-checklist.md) | Executor API compatibility matrix for Delta |
| [06-runtime-reliability.md](06-runtime-reliability.md) | Guard lifecycle, repeated execution, memory and hooks, post-boot errors |
| [07-limitations-open-questions.md](07-limitations-open-questions.md) | Known limitations and unresolved issues |
| [08-recommendations.md](08-recommendations.md) | Safe cleanup and verification roadmap |
| [09-appendix-raw-scans.md](09-appendix-raw-scans.md) | Verbatim scanner outputs (primary evidence for the above) |
| [10-devirtualiser-findings.md](10-devirtualiser-findings.md) | Offline devirtualiser results: interpreter structure, encryption, protection layer, where the lift stops (work in progress) |

## Related material in this repository

| Path | Role |
| --- | --- |
| [`../recovery/`](../recovery) | The hosted payloads the loader fetches (byte-identical to the capture set) |
| [`../original.lua.txt`](../original.lua.txt) | Clean reference source, 2,299,654 B — the analysis baseline for the program map |
| [`../notes/`](../notes) | Pass 3–5 static-cleanup manifests for the reference source (separate work stream) |
| [`../pass5-loadspread.lua.txt`](../pass5-loadspread.lua.txt) | Later cleanup-pass artifact (not part of the restoration chain) |

## Key facts (TL;DR)

- The chain reproduces with exactly **three files**: the loader plus the two
  hosted payloads `[VERIFIED]`.
- The loader reproduces the original wrapper's invocation tail
  `loadstring(src, "Luraph")(buffer)(varargs)` verbatim; only the
  decompression stage is replaced by its captured outputs `[VERIFIED]`.
- `_G.loading` is the only duplicate-initialisation protection in the chain
  and is never reset within a session `[VERIFIED]`.
- The bytecode buffer is fully opaque (entropy 8.000 bits/byte); program-level
  findings come from the clean reference source, which is an adjacent — not
  identical — version of the captured build `[VERIFIED]` / `[INFERRED]`.

Date of analysis: 2026-12-11.
