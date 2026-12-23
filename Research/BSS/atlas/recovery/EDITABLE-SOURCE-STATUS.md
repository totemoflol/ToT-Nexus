# Atlas editable-source recovery status

## Current runnable path

`atlas-loader-v3.lua` on `main` keeps the previously paced VM boot path. It fetches the paced recovered VM source and the matching Base64 buffer from this branch, checks the expected sizes, then calls the returned Atlas entry function. The loader also writes `atlas-recovery-probe.txt` when the executor exposes `writefile`. It records closure metadata only, not player/config contents, and samples the entry both before and shortly after startup.

This preserves the unmodified baseline while gathering runtime structure needed for source recovery. It does **not** yet execute `pass5-loadspread.lua.txt`.

## Why Pass 5 is not standalone

Static inspection of `pass5-loadspread.lua.txt` (2,454,516 bytes; 64,811 lines) finds:

- 304 assignments to `atlasVmHandlers`.
- 10 distinct `atlasVmClosureTemplates["..."]` identifiers are read, but there are zero assignments populating that table in the file.
- The file references `U`, `__vm`, `__closure`, `ref`, `up`, and `val`, but does not define those runtime helpers.
- It uses the shared `u1`–`u53` closure/upvalue pool, whose owning runtime scope is absent.
- The file ends after handler definitions; it has no top-level Atlas entrypoint or invocation.

The clean source is a reference build adjacent to the captured build, not a byte-identical source reconstruction of that captured build. Therefore simply changing the loader URL to Pass 5 would not be a safe source-mode fix.

## Next recovery step

Run `atlas-loader-v3.lua` from `main` in the same executor/session where the baseline normally runs. After Atlas starts, retrieve `atlas-recovery-probe.txt` from the executor workspace and inspect its upvalue metadata. That may identify parts of the hidden closure/runtime scaffold. It is diagnostic evidence, not a guarantee that all source closures can be reconstructed from the live entry.

Do not remove or replace the existing Pass 5 source or the known VM payloads while recovery is incomplete.
