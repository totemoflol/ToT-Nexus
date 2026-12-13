#!/usr/bin/env python3
"""Compare the static lifter with the real interpreter, transition by transition.

    python3 cmp_trace.py LIFT_OUTPUT TRACE_OUTPUT

LIFT_OUTPUT   output of lifter/run_root.luau (contains a '#EDGES' line: every pc -> next pc
              the lifter decided, including the pure jumps it elided)
TRACE_OUTPUT  output of capture/run_trace.luau ('R pc op ...' lines for the root prototype)

Prints how many root transitions the real run made that the lifter has no edge for.  The
lifter may have MORE edges than the real run (it is an over-approximation); it must never
have fewer on a path the real run actually took.
"""
import re
import sys

edges = {}
for line in open(sys.argv[1]):
    if line.startswith("#EDGES"):
        for tok in line.split()[1:]:
            a, rest = tok.split(">")
            b = rest.split(":")[0]
            edges.setdefault(int(a), set()).add(int(b))
prev, miss, n, seen = None, [], 0, set()
for line in open(sys.argv[2]):
    m = re.match(r"R (\d+) (\d+)", line)
    if not m:
        continue
    pc = int(m.group(1))
    seen.add(pc)
    if prev is not None and prev != pc and (prev not in edges or pc not in edges[prev]):
        miss.append((n, prev, pc))
    prev = pc
    n += 1
allp = set(edges) | {b for s in edges.values() for b in s}
print("root steps", n, "distinct pcs", len(seen), "transitions without a lifter edge", len(miss))
print("pcs executed but never reached by the lifter:", len(seen - allp))
if miss:
    print("first missing:", miss[:10])
    sys.exit(1)
