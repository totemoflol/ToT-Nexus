#!/usr/bin/env python3
"""Find decompiled closure factories whose returned function assigns to a
factory parameter.

In the captured VM those parameters are upvalue CELLS (ref/up descriptors):
a write goes back to the parent's register or upvalue. In the decompiled
`local function f(p) return function() p = ... end end` form the parameter is
a by-value copy, so the write is lost to the parent. Each hit is a site that
must be rewritten cell-aware before the reconstruction can be trusted.

Usage: python3 -I factory_cell_writes.py LUAU_AST SOURCE [SOURCE...]
"""
import json
import subprocess
import sys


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


def main():
    luau_ast = sys.argv[1]
    for path in sys.argv[2:]:
        ast = json.loads(subprocess.run([luau_ast, path], check=True, stdout=subprocess.PIPE).stdout)
        total = hits = 0
        print("##", path.split("/")[-1])
        for st in ast["root"]["body"]:
            if st["type"] != "AstStatLocalFunction":
                continue
            fn = st["func"]
            body = fn["body"]["body"]
            if not body or body[-1]["type"] != "AstStatReturn" or not body[-1]["list"] \
                    or body[-1]["list"][0].get("type") != "AstExprFunction":
                continue
            total += 1
            params = {a["location"]: a["name"] for a in fn["args"]}
            written = set()

            def v(n):
                if n["type"] in ("AstStatAssign", "AstStatCompoundAssign"):
                    targets = n["vars"] if n["type"] == "AstStatAssign" else [n["var"]]
                    for t in targets:
                        if t.get("type") == "AstExprLocal" and t["local"]["location"] in params:
                            written.add(params[t["local"]["location"]])
            walk(body[-1]["list"][0], v)
            if written:
                hits += 1
                line = int(st["location"].split(",")[0]) + 1
                print("  line %d  %s  writes param(s): %s" % (line, st["name"]["name"], ", ".join(sorted(written))))
        print("  => %d of %d factories write a captured parameter" % (hits, total))


if __name__ == "__main__":
    main()
