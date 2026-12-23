# 7. Known limitations and unresolved issues

| Issue | Class | Impact and disposition |
| --- | --- | --- |
| The recovery README records SHA-256 `c8658781…` for the obfuscated original, but the stored file (local and remote, byte-identical) hashes to `b51caf53…` | `[VERIFIED]` | None at runtime (the file is never executed). Fix the README hash or re-upload the original capture when convenient. |
| The clean reference source is a different version from the captured build (file-API counts differ: writefile 8 vs 4, readfile 1 vs 4; isfolder/makefolder/listfiles present in the captured build only) | `[INFERRED]` | The component map in [04](04-atlas-component-map.md) is representative, not exact. Keep the reference source clearly labelled as a reference version. |
| No local Luau runtime exists in the analysis sandbox | `[VERIFIED environment]` | Source compilability was proven only by the successful Delta execution; no offline syntax check was performed. |
| Buffer contents remain opaque (entropy 8.000 bits/byte; no plaintext) | `[VERIFIED]` | Program-level conclusions come from the reference source. Devirtualisation intentionally not attempted. |
| Delta's supported-API inventory is not publicly documented | `[VERIFIED search]` | Per-API availability for feature-time APIs cannot be confirmed without runtime probing; see [08](08-recommendations.md), step 3. |
| Two hardcoded endpoints (88.99.190.15, 192.168.0.18:8080) have unknown ownership and availability | `[VERIFIED strings]` | Resource fetch may fall back or fail; the LAN address is a development leftover that only special-cases two filenames. |
| `_G.loading` is never reset within a session | `[VERIFIED]` | By design. Documented rather than changed; bypassing it risks duplicate initialisation (see [06](06-runtime-reliability.md) §6.2). |
| The obfuscated original's recorded provenance (same size, different hash) suggests it is a re-capture or sibling copy rather than corruption | `[INFERRED]` | Cosmetic provenance gap only; the loader never consumes this file. |
