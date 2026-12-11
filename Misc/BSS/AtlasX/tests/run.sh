#!/usr/bin/env bash
# Atlas X checks: build up to date, syntax of every file, lint, offline tests.
#
#   LUAU_BIN_DIR=/path/to/luau-release tests/run.sh
#
# LUAU_BIN_DIR must hold luau, luau-compile and luau-analyze from an official
# Luau release (https://github.com/luau-lang/luau/releases, luau-ubuntu.zip).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
BIN="${LUAU_BIN_DIR:?set LUAU_BIN_DIR to a directory holding luau, luau-compile, luau-analyze}"
cd "$ROOT"

echo "== 1. Build output is up to date (src/Manifest.lua, dist/AtlasX.lua)"
python3 -I tools/build.py --check

echo "== 2. Syntax check (luau-compile) of every Lua file"
count=0
while IFS= read -r -d '' file; do
    "$BIN/luau-compile" --null "$file" > /dev/null
    count=$((count + 1))
done < <(find Main.lua dist src tests -name '*.lua*' -not -path '*/.generated/*' -print0)
echo "PASS  $count files parse"

echo "== 3. Lint (luau-analyze) of the bundle; Roblox/executor globals are expected to be unknown"
lint=$("$BIN/luau-analyze" --formatter=plain dist/AtlasX.lua 2>&1 | grep -v "Unknown global\|UnknownType\|ImplicitReturn" || true)
if [ -n "$lint" ]; then
    echo "$lint"
    echo "FAIL  lint findings"
    exit 1
fi
echo "PASS  no lint findings"

echo "== 4. Offline tests (mock Roblox environment)"
python3 -I tests/gen_sources.py
cd tests
"$BIN/luau" run_tests.luau
