# 2. Execution flow

## 2.1 Flow diagram

The restored execution flow on Roblox Delta (Android) runs in four phases
and 13 steps. Phases 1, 3 and 4 are the original wrapper's own stages,
reproduced verbatim; phase 2 replaces the original decompressor `j` with the
acquisition of its captured outputs. The wrapper's internal stages inside
`j` — stream decoding, the `pcall(loadstring, …)` step and the
`"Luraph Decompression Error"` assert — are preserved by the loader's
loadstring-plus-assert block, so the observable execution semantics are
identical `[VERIFIED]`.

```mermaid
flowchart TD
    subgraph P1["Phase 1 - guards (original, verbatim)"]
        A(["Execute atlas-loader.lua on Delta"]) --> B{"_G.loading already true?"}
        B -- "yes" --> NOOP(["Silent return - no fetch, no boot"])
        B -- "no" --> C["_G.loading = true"]
        C --> D{"getthreadidentity() >= 8?"}
        D -- "no" --> E(["SetCore notification:<br/>Your executor is not supported."])
        D -- "yes" --> F["http_request = request alias if needed"]
    end
    subgraph P2["Phase 2 - payload acquisition (replaced stage)"]
        G["fetch VM source from GitHub raw<br/>(game:HttpGet / httpget / request fallbacks)"] --> H["strip the 146-byte capture header"]
        H --> I{"#src == 232646?"}
        I -- "no" --> ERR1(["error: VM source size mismatch"])
        I -- "yes" --> J["fetch buffer base64 from GitHub raw"]
        J --> K["crypt.base64decode<br/>or pure-Luau fallback decoder"]
        K --> L{"#raw == 1859437?"}
        L -- "no" --> ERR2(["error: VM buffer size mismatch"])
        L -- "yes" --> M["buffer.fromstring(raw)"]
    end
    subgraph P3["Phase 3 - VM boot (original tail)"]
        N["f = loadstring(src, 'Luraph')"] --> O{"type(f) == 'function'?"}
        O -- "no" --> ERR3(["error: 'Luraph Decompression Error: …'<br/>(contains the real compile error)"])
        O -- "yes" --> P["ret = f(buf)"]
    end
    subgraph P4["Phase 4 - Atlas execution"]
        Q["return ret(...)"] --> R(["Atlas boots - verified on Delta"])
    end
    F --> G
    M --> N
    P --> Q
```

## 2.2 The 13 steps

| # | Phase | Step | Nature |
| --- | --- | --- | --- |
| 1 | 1 | `_G.loading` check (already set → silent return) | original, verbatim |
| 2 | 1 | `getthreadidentity() >= 8` check (fail → `SetCore` notification) | original, verbatim |
| 3 | 1 | `http_request` → `request` environment alias | loader addition, harmless |
| 4 | 2 | fetch VM source (`game:HttpGet` → `httpget` → `http_request`/`request`) | replaced stage |
| 5 | 2 | strip the 146-byte capture header (slice from `return setmetatable`) | replaced stage |
| 6 | 2 | size assert: 232,646 bytes | mirrors wrapper constant |
| 7 | 2 | fetch buffer base64 | replaced stage |
| 8 | 2 | base64 decode (`crypt.base64decode` or pure-Luau fallback) | replaced stage |
| 9 | 2 | size assert 1,859,437 bytes; `buffer.fromstring` | mirrors wrapper constant |
| 10 | 3 | `f = loadstring(src, "Luraph")` | original tail |
| 11 | 3 | assert function type (`"Luraph Decompression Error: …"` message) | original tail |
| 12 | 3 | `ret = f(buf)` | original tail |
| 13 | 4 | `return ret(...)` — Atlas boots | original tail |

The two raw URLs fetched in steps 4 and 7:

```text
https://raw.githubusercontent.com/totemoflol/ToT-Nexus/atlas-glm-inputs/Research/BSS/atlas/recovery/atlas-recovered-vm.lua
https://raw.githubusercontent.com/totemoflol/ToT-Nexus/atlas-glm-inputs/Research/BSS/atlas/recovery/atlas-vm-buffer.bin.b64
```

## 2.3 Loader stage map

Stage map with line references into `atlas-loader.lua` (4,830 bytes,
SHA-256 `0be6e0fa…e364e`):

| Lines | Stage | Behaviour |
| --- | --- | --- |
| 22–30 | Guards | `_G.loading` single-load guard; `getthreadidentity >= 8` identity check with `SetCore` notification fallback; verbatim from the original wrapper `[VERIFIED]` |
| 33–34 | Environment alias | Binds `http_request = request` when the executor exposes only the newer `request()` name; harmless when `http_request` already exists `[VERIFIED]` |
| 37–52 | HTTP fetch | Fallback chain: `game:HttpGet`, then `httpget`, then `http_request`/`request` with a table; fails with a clear error naming the URL if no HTTP API works `[VERIFIED]` |
| 55–80 | Base64 decode | Prefers `crypt.base64decode`; falls back to a pure-Luau decoder producing identical bytes `[VERIFIED]` |
| 85–91 | Source prepare | Finds the capture header, slices 232,646 bytes of source, hard-fails on size mismatch `[VERIFIED]` |
| 94–98 | Buffer prepare | Decodes base64 to 1,859,437 bytes, asserts the size, converts with `buffer.fromstring` `[VERIFIED]` |
| 101–105 | Original tail | `loadstring(src, "Luraph")` with the original assert message; `f(buf)`; `return ret(...)` `[VERIFIED]` |

## 2.4 Error surface of the loader

All error paths are explicit, none are silent (except the intentional
guard no-op):

- `"cannot fetch … (no working HTTP API)"` — no HTTP API worked;
- `"VM source payload has unexpected format"` — the source payload lacks
  the expected capture header;
- `"VM source is N bytes, expected 232646"` / `"VM buffer is N bytes,
  expected 1859437"` — size mismatches (corruption, truncation, wrong
  payload);
- `"Luraph Decompression Error: …"` — `loadstring` returned an error
  instead of a function; the message embeds the real compile error;
- `"Your executor is not supported."` — the `SetCore` notification for
  `getthreadidentity() < 8`.
