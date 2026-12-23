#!/usr/bin/env python3
"""Derive the opcode table of the captured interpreter statically.

Interpreter entry [3707] holds four dispatch loops (one per value class of its
selector parameter T). Each loop is

    while true do
        local OP, ... = ARR[f]          -- opcode fetch
        if OP < 113 then ... else ... end   -- binary dispatch tree on OP
    end

This script walks each dispatch tree, tracks the set of opcode values that can
reach every leaf (comparisons <, <=, >, >=, ==, ~= against constants), and
records for every leaf: its opcode values, its source text, and which operand
arrays it reads at the current pc `f` (e.g. `Q[f]`, `M[f]`). The arrays Q, M,
h, k of [3707] are the lazily decoded ones; reading one of them at f is what
materialises a constant (and, for CLOSURE, a child prototype template).

Output: data/opcode-table.json

Usage: python3 -I opcode_table.py LUAU_AST VM_SOURCE OUT_JSON
"""
import json
import re
import subprocess
import sys
import tempfile
import os

MAXOP = 256
LAZY = ("Q", "M", "h", "k")


def ast_of(luau_ast, text):
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="latin-1") as fh:
        fh.write(text)
        p = fh.name
    try:
        return json.loads(subprocess.run([luau_ast, p], check=True, stdout=subprocess.PIPE).stdout)
    finally:
        os.unlink(p)


def span(loc):
    a, b = loc.split(" - ")
    return tuple(int(x) for x in a.split(",")), tuple(int(x) for x in b.split(","))


def main():
    luau_ast, vm_path, out = sys.argv[1:4]
    raw = open(vm_path, "rb").read().decode("latin-1")
    body = raw[raw.index("\nreturn setmetatable") + 1:]
    vm = ast_of(luau_ast, body)
    tbl = vm["root"]["body"][0]["list"][0]["func"]["expr"]["args"][0]
    entry = None
    for it in tbl["items"]:
        k = (it.get("key") or {}).get("value")
        if k == 3707:
            entry = it["value"]
    assert entry is not None, "[3707] not found"
    (l0, c0), (l1, c1) = span(entry["location"])
    assert l0 == 0 and l1 == 0, "VM source is expected on one line"
    src = body  # single line: column == byte offset

    def text(node):
        (a0, b0), (a1, b1) = span(node["location"])
        return src[b0:b1]

    loops = []

    def find_loops(n):
        if isinstance(n, dict):
            if n.get("type") == "AstStatWhile" and n["condition"].get("type") == "AstExprConstantBool":
                b = n["body"]["body"]
                if len(b) >= 2 and b[0]["type"] == "AstStatLocal" and b[0]["values"] \
                        and b[0]["values"][0].get("type") == "AstExprIndexExpr":
                    fetch = b[0]["values"][0]
                    arr = fetch["expr"].get("local", {}).get("name")
                    idx = fetch["index"].get("local", {}).get("name")
                    if idx == "f" and b[1]["type"] == "AstStatIf":
                        loops.append((n, b[0]["vars"][0]["name"], b[0]["vars"][0]["location"], arr, b[1]))
            for k, v in n.items():
                if k != "location" and isinstance(v, (dict, list)):
                    find_loops(v)
        elif isinstance(n, list):
            for v in n:
                find_loops(v)

    find_loops(entry)
    result = {"entry": 3707, "loops": []}

    for loop, opname, oploc, oparr, tree in loops:
        leaves = []

        def cond_sets(cond, allowed):
            """Return (true_set, false_set) for a comparison of opname with a constant."""
            if cond.get("type") == "AstExprGroup":
                return cond_sets(cond["expr"], allowed)
            if cond.get("type") == "AstExprUnary" and cond.get("op") == "Not":
                r = cond_sets(cond["expr"], allowed)
                return None if r is None else (r[1], r[0])
            if cond.get("type") != "AstExprBinary":
                return None
            l, r, op = cond["left"], cond["right"], cond["op"]
            def is_op(x):
                return x.get("type") == "AstExprLocal" and x["local"]["location"] == oploc
            if is_op(l) and r.get("type") == "AstExprConstantNumber":
                c, flip = r["value"], False
            elif is_op(r) and l.get("type") == "AstExprConstantNumber":
                c, flip = l["value"], True
            else:
                return None
            def pred(v):
                a, b = (c, v) if flip else (v, c)
                return {"CompareLt": a < b, "CompareLe": a <= b, "CompareGt": a > b,
                        "CompareGe": a >= b, "CompareEq": a == b, "CompareNe": a != b}[op]
            t = {v for v in allowed if pred(v)}
            return t, allowed - t

        def walk_block(stmts, allowed, prefix=(), suffix=()):
            # A block may wrap the next comparison in declarations/moves before
            # it (e.g. `local m; if Mm < 198 then`) and statements after it.
            # Carry both into every leaf below.
            for i, st in enumerate(stmts):
                if st["type"] == "AstStatIf":
                    if all(x["type"] in ("AstStatLocal", "AstStatAssign") for x in stmts[:i]):
                        if walk_if(st, allowed, prefix + tuple(stmts[:i]), tuple(stmts[i + 1:]) + suffix):
                            return
                    break
            if not allowed:
                return
            leaves.append((sorted(allowed), list(prefix) + list(stmts) + list(suffix)))

        def walk_if(node, allowed, prefix=(), suffix=()):
            cs = cond_sets(node["condition"], allowed)
            if cs is None:
                return False
            t, f_ = cs
            walk_block(node["thenbody"]["body"], t, prefix, suffix)
            eb = node.get("elsebody")
            if eb is None:
                if f_:
                    leaves.append((sorted(f_), list(prefix) + list(suffix)))
            elif eb["type"] == "AstStatIf":
                if not walk_if(eb, f_, prefix, suffix):
                    walk_block([eb], f_, prefix, suffix)
            else:
                walk_block(eb["body"], f_, prefix, suffix)
            return True

        walk_if(tree, set(range(MAXOP)))
        out_leaves = []
        for ops, stmts in leaves:
            code = ";".join(text(s) for s in stmts)
            reads = {a: sorted(set(re.findall(r"(?<![\w.])%s\[f\]" % a, code))) != [] for a in LAZY}
            out_leaves.append({"opcodes": ops, "code": code,
                               "lazy_reads": [a for a in LAZY if reads[a]],
                               "is_closure": "km[-1]" in code or ("[-1]" in code and "[0]" in code and "[-2]" in code),
                               "is_tforprep": "W(U)" in code})
        covered = sorted({o for ops, _ in leaves for o in ops})
        result["loops"].append({"opcode_array": oparr, "opcode_var": opname,
                                "leaves": out_leaves, "opcodes_covered": len(covered)})

    with open(out, "w") as fh:
        json.dump(result, fh, indent=1)
    for i, L in enumerate(result["loops"]):
        cl = [lf["opcodes"] for lf in L["leaves"] if lf["is_closure"]]
        print("loop %d: opcode array %s, %d leaves, %d opcode values covered, CLOSURE opcodes %s" % (
            i, L["opcode_array"], len(L["leaves"]), L["opcodes_covered"], cl))


if __name__ == "__main__":
    main()
