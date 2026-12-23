#!/usr/bin/env python3
"""Catalogue the native (non-virtualised) closure templates in the captured VM.

Luraph compiles some Atlas functions to plain Lua instead of bytecode. They sit
in the interpreter table of atlas-recovered-vm.lua as three-level factories:

    [key] = function(<outer params>)          -- called once with the VM table E
        return function(<middle params>)      -- the CLOSURE opcode calls this
            local A = UV[1]; local B = UV[2]  -- UV = upvalue array (km[km[0]])
            return function(<inner params>)   -- the actual Atlas function
                ... A[6][A[5]] ...             -- cell upvalue (ref/up descriptor)
                ... B ...                      -- value upvalue (val descriptor)
            end
        end
    end

For every template this script records the key, the middle-parameter slot that
receives the upvalue array (Luau binds a duplicated parameter name to its LAST
occurrence), the upvalue indices read and whether each is used as a cell or as
a plain value, the inner arity, and the string constants. Output:

  data/native-templates.csv
  tests/fixtures/native_templates.luau   (slot/argc table used by the tests)

Usage:
  python3 -I extract_native_templates.py --luau-ast PATH --vm-source \
      ../../recovery/atlas-recovered-vm.lua --data ../data --fixtures ../tests/fixtures
"""

import argparse
import collections
import csv
import json
import os
import subprocess
import tempfile

HEADER_MARKER = "\nreturn setmetatable"


def run_ast(luau_ast, text):
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="latin-1") as fh:
        fh.write(text)
        path = fh.name
    try:
        out = subprocess.run([luau_ast, path], check=True, stdout=subprocess.PIPE).stdout
    finally:
        os.unlink(path)
    return json.loads(out)


def walk(node, visit):
    stack = [node]
    while stack:
        n = stack.pop()
        if isinstance(n, dict):
            if "type" in n:
                visit(n)
            for k, v in n.items():
                if k != "location" and isinstance(v, (dict, list)):
                    stack.append(v)
        elif isinstance(n, list):
            stack.extend(n)


def local_name(node):
    if isinstance(node, dict) and node.get("type") == "AstExprLocal":
        return node["local"]["name"], node["local"]["location"]
    return None, None


def analyse_template(key, outer):
    body = outer["body"]["body"]
    if len(body) != 1 or body[0]["type"] != "AstStatReturn" or not body[0]["list"]:
        return None
    middle = body[0]["list"][0]
    if middle.get("type") != "AstExprFunction":
        return None
    mbody = middle["body"]["body"]
    if not mbody or mbody[-1]["type"] != "AstStatReturn" or not mbody[-1]["list"]:
        return None
    inner = mbody[-1]["list"][0]
    if inner.get("type") != "AstExprFunction":
        return None

    margs = middle["args"]
    # The upvalue array is the middle parameter that the body indexes, e.g.
    # `local M = s[1]` or `E[2]`. Resolve which AstLocal (by location) that is.
    arg_locs = {a["location"]: i + 1 for i, a in enumerate(margs)}
    slot_hits = collections.Counter()
    bound = {}          # local name+loc -> upvalue index, from `local X = UV[i]`
    direct_index = collections.Counter()

    for st in mbody[:-1]:
        if st["type"] == "AstStatLocal" and len(st["vars"]) == 1 and len(st["values"]) == 1:
            v = st["values"][0]
            if v.get("type") == "AstExprIndexExpr" and v["index"].get("type") == "AstExprConstantNumber":
                nm, loc = local_name(v["expr"])
                if loc in arg_locs:
                    slot_hits[arg_locs[loc]] += 1
                    bound[(st["vars"][0]["name"], st["vars"][0]["location"])] = int(v["index"]["value"])

    def find_direct(n):
        if n.get("type") == "AstExprIndexExpr" and n["index"].get("type") == "AstExprConstantNumber":
            nm, loc = local_name(n["expr"])
            if loc in arg_locs:
                slot_hits[arg_locs[loc]] += 1
                direct_index[int(n["index"]["value"])] += 1
    walk(inner, find_direct)

    if not slot_hits:
        slot = None
    else:
        slot = slot_hits.most_common(1)[0][0]

    # Usage kind of each bound upvalue inside the inner function.
    usage = {idx: {"cell": 0, "value": 0} for idx in bound.values()}
    loc_to_idx = {loc: idx for (nm, loc), idx in bound.items()}

    def classify(n):
        # X[6][X[5]]  -> cell access
        if n.get("type") == "AstExprIndexExpr":
            base = n["expr"]
            if base.get("type") == "AstExprIndexExpr" and base["index"].get("type") == "AstExprConstantNumber" \
                    and base["index"]["value"] == 6:
                nm, loc = local_name(base["expr"])
                if loc in loc_to_idx:
                    usage[loc_to_idx[loc]]["cell"] += 1
                    usage[loc_to_idx[loc]]["value"] -= 2  # the two X reads counted below
    walk(inner, classify)

    def count_reads(n):
        nm, loc = local_name(n)
        if loc in loc_to_idx:
            usage[loc_to_idx[loc]]["value"] += 1
    walk(inner, count_reads)

    strings = set()
    walk(inner, lambda n: strings.add(n["value"]) if n.get("type") == "AstExprConstantString" else None)

    pattern = []
    for idx in sorted(usage):
        u = usage[idx]
        pattern.append("%d:%s" % (idx, "cell" if u["cell"] > 0 and u["value"] <= 0 else
                                  ("value" if u["cell"] == 0 else "mixed")))
    for idx in sorted(direct_index):
        if idx not in usage:
            pattern.append("%d:lazy" % idx)

    return {
        "key": key,
        "outer_params": ",".join(a["name"] for a in outer["args"]) + (",..." if outer.get("vararg") else ""),
        "middle_params": ",".join(a["name"] for a in margs) + (",..." if middle.get("vararg") else ""),
        "upvalue_slot": slot,
        "argc": len(margs),
        "upvalue_indices": " ".join(str(i) for i in sorted(set(bound.values()) | set(direct_index))),
        "upvalue_usage": " ".join(pattern),
        "inner_params": len(inner["args"]),
        "inner_vararg": bool(inner.get("vararg")),
        "strings": " | ".join(sorted(strings))[:300],
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--luau-ast", required=True)
    ap.add_argument("--vm-source", required=True)
    ap.add_argument("--data", required=True)
    ap.add_argument("--fixtures", required=True)
    args = ap.parse_args()

    raw = open(args.vm_source, "rb").read().decode("latin-1")
    pos = raw.find(HEADER_MARKER)
    if pos < 0:
        raise SystemExit("unexpected VM source header")
    src = raw[pos + 1:]
    ast = run_ast(args.luau_ast, src)
    tbl = ast["root"]["body"][0]["list"][0]["func"]["expr"]["args"][0]

    rows, other = [], collections.Counter()
    for it in tbl["items"]:
        v = it["value"]
        k = it.get("key") or {}
        key = k.get("value")
        if v.get("type") != "AstExprFunction":
            other[v.get("type")] += 1
            continue
        r = analyse_template(key, v)
        if r is None:
            other["interpreter-function"] += 1
            continue
        rows.append(r)

    os.makedirs(args.data, exist_ok=True)
    os.makedirs(args.fixtures, exist_ok=True)
    cols = ["key", "outer_params", "middle_params", "upvalue_slot", "argc", "upvalue_indices",
            "upvalue_usage", "inner_params", "inner_vararg", "strings"]
    rows.sort(key=lambda r: (isinstance(r["key"], str), r["key"]))
    with open(os.path.join(args.data, "native-templates.csv"), "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)

    with open(os.path.join(args.fixtures, "native_templates.luau"), "w") as fh:
        fh.write("-- Generated by tools/extract_native_templates.py; do not edit.\n")
        fh.write("-- key -> { slot = middle parameter receiving the upvalue array, argc = middle arity }\n")
        fh.write("return {\n")
        for r in rows:
            if r["upvalue_slot"] is not None and isinstance(r["key"], (int, float)):
                fh.write("    [%d] = { slot = %d, argc = %d, inner = %d },\n"
                         % (r["key"], r["upvalue_slot"], r["argc"], r["inner_params"]))
        fh.write("}\n")

    summary = {
        "templates": len(rows),
        "templates_with_upvalues": sum(1 for r in rows if r["upvalue_slot"] is not None),
        "non_template_entries": dict(other),
    }
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
