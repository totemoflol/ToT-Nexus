# 8. Safe cleanup and verification roadmap

The sequence keeps the working baseline untouched until each change is
individually verified. All loader modifications happen on a development
copy; the baseline loader (SHA-256 `0be6e0fa…e364e`) is never edited in
place.

| Step | Action | Detail |
| --- | --- | --- |
| 1 | Repository hygiene | Correct the recovery README hash for the obfuscated original (or re-upload the original capture and re-record hashes); keep the base64 payload as the only hosted buffer form; note in the README that the reference source is a reference version, not the captured build. |
| 2 | Freeze the baseline | Record the baseline loader hash in the repository alongside the payload hashes so future changes are detectable (done: [01-restoration-chain.md](01-restoration-chain.md) §1.3); keep the dev copy as the only mutable file. |
| 3 | Runtime feature sweep on Delta | Exercise the feature-time APIs from [05](05-executor-api-checklist.md) in a live session: hook-dependent features, clipboard copy, config save/import (writefile/readfile), and a dashboard action; capture any nil-call errors and map them to the API matrix. |
| 4 | Optional instrumentation pass | On the dev copy only, wrap the executor globals listed in [05](05-executor-api-checklist.md) with call counters, run one session, and record which APIs the captured build actually touches; revert the instrumentation afterwards. |
| 5 | Resilience options | If the GitHub payload host or the resource tiers ever become unreliable, mirror the two payload files and pre-set `_G.weburl` / `_G.serverurl` to the mirror before executing the loader (the program honours these overrides). |
| 6 | Re-run protocol | To re-run Atlas within a session, rejoin the server rather than resetting `_G.loading`; this preserves the single-initialisation semantics the upstream design intends. |

Deliberately deferred: deeper de-obfuscation, hook-restoration auditing and
buffer decoding. The restoration chain already meets its goal, and every
deferred item adds risk without adding execution capability. If a future
need arises, the clean reference source plus the captured buffer are the
correct starting materials, and the development copy is the correct place
to experiment.
