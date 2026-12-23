#!/usr/bin/env python3
"""List every __closure() site in Pass 5 with its upvalue lineage.

For child upvalue i the descriptor says where it comes from:
  ref(x)  -> new/shared cell on the parent's local x   (kind 3)
  up(uN)  -> the parent's own upvalue cell N           (kind 2)
  val(x)  -> copy of the parent's local x              (kind 0)

Usage: python3 -I closure_sites.py PASS5 OUT_CSV
"""
import csv
import re
import sys

src = open(sys.argv[1], encoding="latin-1").read().split("\n")
handler = None
rows = []
for no, line in enumerate(src, start=1):
    m = re.match(r"atlasVmHandlers\[(\d+)\] = function", line)
    if m:
        handler = int(m.group(1))
    for c in re.finditer(r"__closure\((atlasVmClosureTemplates\[\"[^\"]+\"\]|K_\w+|atlasVmHandlers\[\d+\]), \{(.*?)\}\)", line):
        descs = re.findall(r"\b(ref|up|val)\(([^()]*)\)", c.group(2))
        rows.append({
            "parent_handler": handler, "line": no, "target": c.group(1),
            "target_kind": "virtualised prototype (missing from Pass 5)" if c.group(1).startswith("atlasVmHandlers")
            else "unresolved template id",
            "upvalue_count": len(descs),
            "lineage": " ".join("u%d<-%s(%s)" % (i + 1, k, a) for i, (k, a) in enumerate(descs)),
        })
with open(sys.argv[2], "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)
print(len(rows), "closure sites")
