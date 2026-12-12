# Atlas source-work guide

This guide defines the practical scope for code-maintenance work in this folder.

## Goal

Work on the existing Atlas-related Lua files in this repository. The immediate goal is to identify which files contain readable, editable program logic, make those files easier to understand and maintain, and produce a standalone executable result only where the available source is complete enough to support it.

Do not replace the existing project with Atlas X or another imitation. Preserve the current V3 loader and all source/recovery artifacts unless a specific, independently justified change is requested.

## Start here

Inspect these files first, in this order:

1. `original.lua.txt`
2. `pass5-loadspread.lua.txt`
3. `pass5-loadspread.patch`
4. `notes/`
5. `recovery-work/reconstructed/atlas-native-templates.lua`
6. `recovery-work/docs/` and `recovery-work/tests/`

Treat the filenames as clues, not proof of completeness. Verify each file by reading its contents, checking syntax, tracing dependencies, and comparing related versions.

## Work that is in scope

- Read and explain existing readable Lua/Luau code.
- Improve names, formatting, comments, structure, and maintainability where the behaviour is understood.
- Find and fix ordinary syntax errors, control-flow bugs, missing local definitions, and dependency wiring in editable source.
- Compare the existing source artifacts and identify which contains the most complete readable implementation.
- Recover omitted readable functions from other already-present source files when their relationship and intended behaviour can be established from the repository.
- Build a clean, editable output from source that is already available in readable form.
- Run the repository's existing offline tests, add tests for ordinary code changes, and clearly distinguish offline checks from live executor testing.
- Keep a change log that identifies the exact source file, function, reason, and verification for each modification.

## Boundaries and accuracy

Some repository files are captured runtime payloads, interpreter material, or diagnostic artifacts rather than ordinary standalone source. Do not treat a successful parse as proof that a file is a complete executable program.

Do not attempt to reconstruct unavailable implementation by defeating a third-party protection mechanism or by extracting protected runtime internals. If a required dependency is not present in readable source, document the missing dependency and continue with independent editable portions.

Never claim that protected or missing implementation has been recovered when it has not. Do not hide the provenance or limitations of files. Do not delete, rename, or overwrite original inputs.

## Required workflow

1. Report the current `main` commit and list the Atlas files inspected.
2. Classify each candidate source file as: readable and self-contained; readable but incomplete; generated/annotated; runtime payload; or diagnostic/reference material.
3. Identify the best editable source candidate and list its concrete missing dependencies.
4. Make a small, reversible improvement to ordinary readable code first.
5. Run relevant syntax checks and tests. Report exactly what was and was not tested.
6. Only then continue with further cleanup or assembly.
7. Commit directly to `main` only after checking the diff and confirming no original inputs or the V3 loader were unintentionally changed.

## Expected result

Deliver the maximum maintainable, editable Lua/Luau source supported by the files already present. Preserve Atlas's existing structure and behaviour wherever the readable source demonstrates them. If a complete standalone script cannot be produced from the available readable files, explain precisely which source dependencies are missing instead of substituting a different project.
