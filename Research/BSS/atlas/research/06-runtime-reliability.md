# 6. Runtime reliability findings

## 6.1 Guard lifecycle

`_G.loading` is checked and set by the original wrapper and by the loader;
it is never read or reset anywhere else — zero occurrences in the VM source
and in the clean reference source `[VERIFIED]`. Lifecycle:

- set once at the start of the first execution;
- held `true` for the entire Lua state;
- cleared only when the executor context is recreated — on Delta that means
  leaving and rejoining the server (or restarting the executor).

Within one server session, any second execution returns silently at the
guard `[VERIFIED]`. The guard is intentional upstream design, not a defect:
it prevents duplicate initialisation and must not be removed or reset
casually, per the project constraint.

## 6.2 Repeated execution and duplicate initialisation

| Case | Behaviour | Evidence |
| --- | --- | --- |
| Re-run the loader in the same session | Silent no-op; costs nothing — the guard is the loader's first statement, so the HTTP fetches never happen when the guard short-circuits | `[VERIFIED]` |
| Bypass the guard (`_G.loading = nil`) and re-run | The loader re-fetches and boots a second VM instance — duplicate UI, duplicate hooks, duplicated state | `[INFERRED]`; the program has no internal re-entry protection of its own (no second guard exists in the machine source or the program) `[VERIFIED]` |
| Rejoin the server | The Lua state is recreated, the flag is false again, the loader runs cleanly — the supported way to re-run Atlas | `[VERIFIED semantics]` |

## 6.3 Memory, hooks and connections

- The loader itself is stateless after it returns: the fetched text strings
  (~2.7 MB together) become garbage once the buffer is built, and only the
  VM's own retained state persists `[VERIFIED for the loader code,
  INFERRED for what the machine retains]`.
- The 1,859,437-byte buffer is necessarily retained for the session because
  the interpreter reads from it — by design, not a leak `[INFERRED]`.
- The program creates ~28 signal connections and up to 19 function hooks in
  the reference version; hooks are restorable through `restorefunction` and
  the hook manager tracks them with `isfunctionhooked` `[VERIFIED counts]`;
  whether every hook is restored on unload is not established `[INFERRED]`.
- Nothing persists beyond the Lua state: rejoining the server clears all
  of the above `[VERIFIED semantics]`.

## 6.4 Errors possible after a successful boot

| Category | Trigger | Evidence / behaviour |
| --- | --- | --- |
| Missing executor API at feature time | A feature dereferences an API Delta does not provide | Register-dispatch list in [05](05-executor-api-checklist.md); the error would surface as a nil-call at feature use `[VERIFIED list, INFERRED failure form]` |
| Remote resource failure | GitHub Pages, the atlasbss repo, or the IP fallback unreachable | Tiered fetch with `_G.serverurl`/`_G.weburl` overrides `[VERIFIED]`; failure surfaces as a fetch error inside the program |
| Telemetry failure | gumtune API unreachable | pcall-wrapped POST with failure notification `[VERIFIED]` |
| Game-context drift | A BSS update renames remotes or fields | The program references PlayerSettingsEvent, ItemPackageEvent and field names `[VERIFIED strings]`; would break features, not the boot |
| VM integrity | Buffer or source altered | Bytecode decode is XOR-based `[INFERRED]`; sizes are asserted by the loader `[VERIFIED]`, so accidental corruption is caught before execution |
