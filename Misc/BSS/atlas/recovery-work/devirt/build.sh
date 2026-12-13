#!/usr/bin/env bash
# Build the Atlas devirtualiser workspace and run its offline checks.
#
#   LUAU_BIN_DIR=/path/with/luau-and-luau-ast STYLUA=/path/to/stylua ./build.sh OUT_DIR [check]
#
# Needs: python3, the official Luau release binaries (luau, luau-ast) and StyLua 2.x.
# Reads (never writes) ../../recovery/*.  Everything generated lands in OUT_DIR.
# Nothing here is run in Roblox.  "check" runs the lifter on the root prototype and compares
# it with the real interpreter's trace (see tools/cmp_trace.py).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ATLAS="$(cd "$HERE/../.." && pwd)"
OUT="${1:?usage: build.sh OUT_DIR [check]}"
LUAU="${LUAU_BIN_DIR:?set LUAU_BIN_DIR}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

echo "[1/4] formatted copy of the interpreter and its AST"
STYLUA="${STYLUA:?set STYLUA}" "$ATLAS/recovery-work/tools/format_vm.sh" "$OUT/vm.fmt.lua" >/dev/null
"$LUAU/luau-ast" "$OUT/vm.fmt.lua" > "$OUT/vm.ast.json"

echo "[2/4] opcode tables of the four dispatch loops -> handlers.luau"
( cd "$OUT" && python3 "$HERE/tools/extract_ops.py" && python3 "$HERE/tools/transpile.py" )
"$LUAU/luau-compile" --text "$OUT/handlers.luau" > /dev/null

echo "[3/4] instrumented copies of the payload"
python3 "$HERE/capture/gen_capture.py" "$ATLAS" "$OUT"

echo "[4/4] lifter and capture runners"
cp "$HERE"/lifter/*.luau "$HERE"/capture/run_trace.luau "$OUT/"
"$LUAU/luau-compile" --text "$OUT/rt.luau" > /dev/null
"$LUAU/luau-compile" --text "$OUT/lift.luau" > /dev/null
echo "built into $OUT"

if [ "${2:-}" = "check" ]; then
  ( cd "$OUT"
    "$LUAU/luau" run_trace.luau > trace.out 2>&1 || true
    "$LUAU/luau" run_root.luau > root.out 2>&1
    python3 "$HERE/tools/cmp_trace.py" root.out trace.out )
fi
