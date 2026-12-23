#!/usr/bin/env python3
"""Build the two readable reconstruction files in recovery-work/reconstructed/.

1. atlas-native-templates.lua
   Every native (non-virtualised) closure template from the captured VM
   (recovery/atlas-recovered-vm.lua), formatted with StyLua and annotated with
   its CLOSURE calling convention (upvalue-array slot, per-upvalue cell/value
   usage) and, where the evidence supports it, the decompiled factory it
   corresponds to in original.lua.txt / pass5-loadspread.lua.txt.
   This is code that runs in the working V3 build; it is reformatted, not
   rewritten. The file returns a table keyed like the interpreter table, so
   tests can instantiate templates from it instead of from the VM payload.

2. atlas-pass6-annotated.lua
   pass5-loadspread.lua.txt plus comment lines only. Every added line starts
   with "-- [pass6]"; tools/verify_pass6.py strips them and checks the result
   is byte-identical to Pass 5. Annotations give, per handler, the recovered
   status, upvalue-usage evidence and lifter defects, and flag the decompiled
   factories that lose upvalue-cell writes.

Usage:
  python3 -I build_reconstruction.py --luau-ast PATH --stylua PATH --atlas ATLAS_DIR
"""

import argparse
import csv
import json
import os
import subprocess
import tempfile

PFX = "-- [pass6]"


def ast_of(luau_ast, path):
    return json.loads(subprocess.run([luau_ast, path], check=True, stdout=subprocess.PIPE).stdout)


def walk(node, visit):
    st = [node]
    while st:
        n = st.pop()
        if isinstance(n, dict):
            if "type" in n:
                visit(n)
            for k, v in n.items():
                if k != "location" and isinstance(v, (dict, list)):
                    st.append(v)
        elif isinstance(n, list):
            st.extend(n)


def features(node):
    out = set()

    def v(n):
        if n["type"] == "AstExprConstantString":
            out.add("s:" + n["value"])
        elif n["type"] == "AstExprIndexName":
            out.add("f:" + n["index"])
    walk(node, v)
    return out


def factories(ast):
    res = []
    for st in ast["root"]["body"]:
        if st["type"] != "AstStatLocalFunction":
            continue
        fn = st["func"]
        b = fn["body"]["body"]
        if not b or b[-1]["type"] != "AstStatReturn" or not b[-1]["list"] \
                or b[-1]["list"][0].get("type") != "AstExprFunction":
            continue
        inner = b[-1]["list"][0]
        res.append({
            "name": st["name"]["name"],
            "line": int(st["location"].split(",")[0]) + 1,
            "np": len(fn["args"]),
            "feat": features(inner),
        })
    return res


def jaccard(a, b):
    if not a and not b:
        return 1.0
    return len(a & b) / len(a | b)


def build_templates(args, atlas, out_dir):
    raw = open(os.path.join(atlas, "recovery/atlas-recovered-vm.lua"), "rb").read().decode("latin-1")
    src = raw[raw.index("\nreturn setmetatable") + 1:]
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="latin-1") as fh:
        fh.write(src)
        vm_path = fh.name
    vm = ast_of(args.luau_ast, vm_path)
    os.unlink(vm_path)
    tbl = vm["root"]["body"][0]["list"][0]["func"]["expr"]["args"][0]

    rows = {r["key"]: r for r in csv.DictReader(open(os.path.join(atlas, "recovery-work/data/native-templates.csv")))}
    orig = factories(ast_of(args.luau_ast, os.path.join(atlas, "original.lua.txt")))
    p5 = factories(ast_of(args.luau_ast, os.path.join(atlas, "pass5-loadspread.lua.txt")))

    # original vN -> pass5 name (surviving factories are identical in body features)
    orig_to_p5 = {}
    for o in orig:
        best = [p for p in p5 if p["np"] == o["np"] and p["feat"] == o["feat"]]
        if len(best) == 1:
            orig_to_p5[o["name"]] = best[0]["name"]

    def span(loc):
        a, b = loc.split(" - ")
        return int(a.split(",")[1]), int(b.split(",")[1])

    parts = []
    stats = {"templates": 0, "matched": 0, "ambiguous": 0}
    for it in tbl["items"]:
        key = (it.get("key") or {}).get("value")
        if str(key) not in rows:
            continue
        r = rows[str(key)]
        s, e = span(it["value"]["location"])
        text = src[s:e]
        feat = features(it["value"])
        nups = len([u for u in r["upvalue_usage"].split() if not u.endswith(":lazy")])
        cands = sorted(((jaccard(o["feat"], feat), o["name"], o["line"]) for o in orig if o["np"] == nups),
                       reverse=True)
        match = ""
        stats["templates"] += 1
        if cands and cands[0][0] >= 0.7 and feat:
            top = [c for c in cands if c[0] == cands[0][0]]
            names = ", ".join("%s (original.lua.txt:%d%s)" % (
                c[1], c[2], "; Pass 5: " + orig_to_p5[c[1]] if c[1] in orig_to_p5 else "") for c in top[:3])
            match = "%s%s, similarity %.2f" % ("one of: " if len(top) > 1 else "", names, cands[0][0])
            stats["matched"] += 1
            if len(top) > 1:
                stats["ambiguous"] += 1
        header = [
            "-- native template [%s]" % key,
            "--   CLOSURE convention: upvalue array -> middle parameter %s of %s" % (r["upvalue_slot"] or "-", r["argc"]),
            "--   upvalues: %s" % (r["upvalue_usage"] or "none"),
            "--   decompiled counterpart: %s" % (match or "not identified (no evidence-backed match)"),
        ]
        parts.append("\n".join(header) + "\nT[%s] = %s\n" % (json.dumps(key), text))

    body = "\n".join(parts)
    out_path = os.path.join(out_dir, "atlas-native-templates.lua")
    preamble = (
        "--!nonstrict\n"
        "--=============================================================================\n"
        "-- Atlas native closure templates, recovered verbatim from the captured VM\n"
        "--\n"
        "-- Source: recovery/atlas-recovered-vm.lua (the VM the working V3 loader runs).\n"
        "-- These are the Atlas functions Luraph compiled to plain Lua instead of VM\n"
        "-- bytecode. Each entry is the interpreter table's three-level factory,\n"
        "-- reformatted by StyLua; identifiers and logic are untouched.\n"
        "--\n"
        "--   T[key](E)                 -> middle   (E = interpreter table; only the\n"
        "--                                          templates that read E need it)\n"
        "--   middle(..., UV, ...)      -> the Atlas closure; UV is the upvalue array\n"
        "--                                placed at the recorded parameter slot\n"
        "--   cell upvalue  : UV[i][6][UV[i][5]]   (ref/up descriptor)\n"
        "--   value upvalue : UV[i]                (val descriptor)\n"
        "--\n"
        "-- Use runtime/atlas-lifter-runtime.luau (Runtime.template/__closure) to\n"
        "-- instantiate them. Generated by tools/build_reconstruction.py.\n"
        "--=============================================================================\n\n"
        "local T = {}\n\n")
    with open(out_path, "w", encoding="latin-1") as fh:
        fh.write(preamble + body + "\nreturn T\n")
    cfg = os.path.join(out_dir, ".stylua.toml")
    with open(cfg, "w") as fh:
        fh.write('syntax = "Luau"\ncolumn_width = 120\nindent_type = "Spaces"\nindent_width = 4\n')
    subprocess.run([args.stylua, "--config-path", cfg, out_path], check=True)
    os.unlink(cfg)
    return stats


def build_pass6(atlas, out_dir):
    data = os.path.join(atlas, "recovery-work/data")
    inv = {int(r["index"]): r for r in csv.DictReader(open(os.path.join(data, "handler-inventory.csv")))}
    ups = {}
    for r in csv.DictReader(open(os.path.join(data, "upvalue-usage.csv"))):
        ups.setdefault(int(r["handler"]), []).append(r)
    lost = {}
    section = ""
    for line in open(os.path.join(data, "factory-cell-writes.txt")):
        line = line.strip()
        if line.startswith("##"):
            section = line[3:]
        elif line.startswith("line ") and section.startswith("pass5"):
            parts = line.split()
            lost[int(parts[1])] = line.split("writes param(s): ")[1]

    src = open(os.path.join(atlas, "pass5-loadspread.lua.txt"), encoding="latin-1").read()
    lines = src.split("\n")
    out = []
    header = [
        "=============================================================================",
        "Atlas Pass 6 (annotated edition) - built on Pass 5, COMMENTS ONLY",
        "Every line that starts with '-- [pass6]' was added; removing them gives",
        "pass5-loadspread.lua.txt byte-for-byte (tools/verify_pass6.py checks this).",
        "",
        "Recovered runtime contract (evidence: recovery-work/docs/02-runtime-components.md):",
        "  U            = interpreter local U = E.vl, the generic-for coroutine trampoline",
        "  __vm(E)      = marker for the interpreter table E; only ever passed to U",
        "  coroutine.wrap(U)(__vm(E), f, s, c) + later wrapFn = coroutine.wrap(U)",
        "               = ONE primed iterator in the original (TFORPREP). As written here",
        "                 the lifter created three coroutines; the loop iterator is unprimed",
        "                 and errors on first use. Repair: `for k, v in f, s, c do`.",
        "  __closure(T, {...}) = CLOSURE opcode; ref = cell on a frame register,",
        "                 up = enclosing closure's cell, val = value copy",
        "  uN           = upvalue N of THAT prototype (not a shared pool); its owner is",
        "                 the parent prototype, which is missing for most handlers",
        "  K_* / atlasVmClosureTemplates[...] = templates the lifter did not resolve",
        "",
        "Status values (data/handler-inventory.csv): structurally-complete,",
        "needs-tforprep-repair, lifter-failures, stub (body not lifted).",
        "This file is NOT executable on its own: see docs/03-compatibility-report.md.",
        "=============================================================================",
    ]
    out.extend(PFX + (" " + h if h else "") for h in header)

    for i, line in enumerate(lines, start=1):
        if i in lost:
            out.append(PFX + " LOST CELL WRITE: in the captured VM the parameter(s) %s are" % lost[i])
            out.append(PFX + " upvalue CELLS; here they are by-value copies, so assignments inside")
            out.append(PFX + " the returned function never reach the caller (see tests/test-runtime.luau).")
        if line.startswith("atlasVmHandlers[") and "] = function" in line:
            idx = int(line[len("atlasVmHandlers["):line.index("]")])
            r = inv[idx]
            defects = []
            for col, label in (("tforprep_sites", "generic-for sites to repair"),
                               ("__badjump", "__badjump"), ("__missing", "__missing"),
                               ("untranslated:badop", "untranslated badop"),
                               ("untranslated:err:big expression", "untranslated big expression"),
                               ("untranslated:junk", "junk markers (opaque-predicate branches)"),
                               ("stub_infinite_loops", "empty `while true do end` stubs")):
                n = int(r.get(col) or 0)
                if n:
                    defects.append("%d %s" % (n, label))
            out.append(PFX + " prototype %d | status: %s | upvalues: %s" % (
                idx, r["status"], r["upvalues_used"] or "none"))
            if r["closure_targets"]:
                out.append(PFX + "   closures: " + r["closure_targets"])
            if r["unresolved_constants"]:
                out.append(PFX + "   unresolved constants: " + r["unresolved_constants"])
            if r["program_globals"]:
                out.append(PFX + "   Atlas globals read: " + r["program_globals"])
            if defects:
                out.append(PFX + "   lifter defects: " + "; ".join(defects))
            for u in ups.get(idx, []):
                ev = []
                if u["methods_called"]:
                    ev.append("methods " + u["methods_called"])
                if u["fields_read"]:
                    ev.append("fields " + u["fields_read"])
                if int(u["called_directly"]):
                    ev.append("called directly x%s" % u["called_directly"])
                if int(u["writes"]):
                    ev.append("ASSIGNED x%s (write goes to the parent's cell)" % u["writes"])
                if not ev:
                    ev.append("read/passed only")
                out.append(PFX + "   %s: %s" % (u["upvalue"], "; ".join(ev))[:220])
        out.append(line)

    path = os.path.join(out_dir, "atlas-pass6-annotated.lua")
    with open(path, "w", encoding="latin-1", newline="") as fh:
        fh.write("\n".join(out))
    return len(out) - len(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--luau-ast", required=True)
    ap.add_argument("--stylua", required=True)
    ap.add_argument("--atlas", required=True)
    args = ap.parse_args()
    atlas = os.path.abspath(args.atlas)
    out_dir = os.path.join(atlas, "recovery-work/reconstructed")
    os.makedirs(out_dir, exist_ok=True)
    stats = build_templates(args, atlas, out_dir)
    added = build_pass6(atlas, out_dir)
    print(json.dumps({"native_templates": stats, "pass6_comment_lines_added": added}, indent=2))


if __name__ == "__main__":
    main()
