#!/usr/bin/env bash
# Write a StyLua-formatted, read-only copy of the captured VM source for reading.
#   STYLUA=/path/to/stylua ./format_vm.sh [OUT]
# Default OUT: recovery-work/tests/.generated/atlas-vm.formatted.lua (git-ignored).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ATLAS="$(cd "$HERE/../.." && pwd)"
OUT="${1:-$HERE/../tests/.generated/atlas-vm.formatted.lua}"
mkdir -p "$(dirname "$OUT")"
python3 -I - "$ATLAS/recovery/atlas-recovered-vm.lua" "$OUT" <<'PY'
import sys
raw = open(sys.argv[1], "rb").read().decode("latin-1")
open(sys.argv[2], "w", encoding="latin-1").write(raw[raw.index("\nreturn setmetatable") + 1:])
PY
CFG="$(mktemp)"
printf 'syntax = "Luau"\ncolumn_width = 160\nindent_type = "Spaces"\nindent_width = 2\n' > "$CFG"
"${STYLUA:?set STYLUA to a stylua binary}" --config-path "$CFG" "$OUT"
rm -f "$CFG"
echo "formatted VM written to $OUT ($(wc -l < "$OUT") lines)"
