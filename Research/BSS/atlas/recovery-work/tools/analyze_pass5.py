#!/usr/bin/env python3
"""Static inventory of the Atlas Pass 5 lifter output.

Reads pass5-loadspread.lua.txt through the official Luau parser (luau-ast) and
writes reproducible inventories into recovery-work/data/:

  handler-inventory.csv     one row per atlasVmHandlers[N] prototype
  upvalue-usage.csv         one row per (handler, uN) pair with usage evidence
  global-dependencies.csv   every free name in Pass 5, classified
  missing-prototypes.txt    handler indices the lifter never emitted
  summary.json              aggregate counts quoted by the reports

Nothing is modified. Usage:

  python3 -I analyze_pass5.py --luau-ast /path/to/luau-ast \
      --source ../../pass5-loadspread.lua.txt --out ../data
"""

import argparse
import collections
import csv
import json
import os
import re
import subprocess
import sys

# ---------------------------------------------------------------------------
# Free-name classification
# ---------------------------------------------------------------------------

LUAU_STDLIB = {
    "assert", "bit32", "buffer", "coroutine", "debug", "error", "getfenv",
    "getmetatable", "ipairs", "math", "newproxy", "next", "os", "pairs",
    "pcall", "print", "rawequal", "rawget", "rawlen", "rawset", "select",
    "setfenv", "setmetatable", "string", "table", "tonumber", "tostring",
    "type", "unpack", "utf8", "vector", "xpcall", "_G", "require",
}
ROBLOX_API = {
    "game", "workspace", "script", "Enum", "Instance", "Vector2", "Vector3",
    "CFrame", "Color3", "UDim", "UDim2", "Rect", "TweenInfo", "RaycastParams",
    "Ray", "BrickColor", "NumberRange", "NumberSequence", "ColorSequence",
    "NumberSequenceKeypoint", "ColorSequenceKeypoint", "Region3", "DateTime",
    "Random", "PhysicalProperties", "Path2DControlPoint", "task", "wait",
    "delay", "spawn", "tick", "time", "typeof", "warn", "settings",
    "UserSettings", "Font", "OverlapParams", "Faces", "Axes", "elapsedTime",
}
EXECUTOR_API = {
    "hookfunction", "restorefunction", "isfunctionhooked", "newcclosure",
    "iscclosure", "islclosure", "getconnections", "firesignal",
    "fireclickdetector", "firetouchinterest", "fireproximityprompt",
    "getupvalue", "getupvalues", "setupvalue", "getthreadidentity",
    "setthreadidentity", "identifyexecutor", "getgenv", "getrenv", "gethui",
    "cloneref", "writefile", "readfile", "isfile", "isfolder", "makefolder",
    "listfiles", "delfile", "appendfile", "setclipboard", "request",
    "http_request", "syn", "loadstring", "getrawmetatable", "setreadonly",
    "hookmetamethod", "getnamecallmethod", "checkcaller", "crypt",
    "queue_on_teleport", "getcustomasset", "setfpscap",
}
# Names introduced by the Luraph lifter, not by Atlas.
LIFTER_RUNTIME = {
    "U": "interpreter local U = E.vl (generic-for coroutine trampoline)",
    "E": "Luraph VM self table (setmetatable({...}) receiver of :ul)",
    "__vm": "lifter marker: argument is VM-internal state, not an Atlas value",
    "__closure": "lifter rendering of the CLOSURE opcode (native template instantiation)",
    "ref": "CLOSURE upvalue descriptor kind 3: open cell on a frame register",
    "up": "CLOSURE upvalue descriptor kind 2: pass enclosing closure's cell through",
    "val": "CLOSURE upvalue descriptor kind 0: capture register value by copy",
    "__untranslated": "lifter failure marker (junk/badop/err)",
    "__badjump": "lifter failure marker: computed jump target not resolved",
    "__missing": "lifter failure marker: jump to a label that was not emitted",
    "__set": "lifter rendering of a VM-internal store",
    "INF": "lifter constant rendering of math.huge",
}
UPVALUE_RE = re.compile(r"^u(\d+)$")
KCONST_RE = re.compile(r"^K_\w+$")


def classify(name):
    if name in LIFTER_RUNTIME:
        return "lifter-runtime", LIFTER_RUNTIME[name]
    m = UPVALUE_RE.match(name)
    if m:
        n = int(m.group(1))
        if n <= 53:
            return "upvalue-slot", "closure upvalue index %d of the enclosing prototype" % n
        return "lifter-defect", "upvalue index %d is outside the 1..53 range (decode error)" % n
    if KCONST_RE.match(name):
        return "lifter-constant", "constant/template the lifter could not resolve"
    if name in LUAU_STDLIB:
        return "luau-stdlib", ""
    if name in ROBLOX_API:
        return "roblox-api", ""
    if name in EXECUTOR_API:
        return "executor-api", ""
    return "program-global", "Atlas global: set by a prototype missing from Pass 5, or a lifter mis-resolution"


# ---------------------------------------------------------------------------
# AST helpers
# ---------------------------------------------------------------------------

def loc_lines(loc):
    a, b = loc.split(" - ")
    return int(a.split(",")[0]) + 1, int(b.split(",")[0]) + 1


def children(node):
    if isinstance(node, dict):
        for k, v in node.items():
            if k in ("location",):
                continue
            if isinstance(v, (dict, list)):
                yield v
    elif isinstance(node, list):
        for v in node:
            yield v


def walk(node, visit, parent=None):
    """Iterative pre-order walk calling visit(node, parent)."""
    stack = [(node, parent)]
    while stack:
        n, p = stack.pop()
        if isinstance(n, dict):
            if "type" in n:
                visit(n, p)
                nxt = n
            else:
                nxt = p
            for c in children(n):
                stack.append((c, nxt))
        elif isinstance(n, list):
            for c in n:
                stack.append((c, p))


def global_name(node):
    if isinstance(node, dict) and node.get("type") == "AstExprGlobal":
        return node["global"]
    return None


# ---------------------------------------------------------------------------
# Analysis
# ---------------------------------------------------------------------------

def analyse(ast, lines):
    body = ast["root"]["body"]
    handlers = []
    globals_all = collections.Counter()
    globals_writes = collections.Counter()

    def collect_globals(node):
        def v(n, p):
            g = global_name(n)
            if g:
                globals_all[g] += 1
            if n.get("type") == "AstStatAssign":
                for t in n["vars"]:
                    gg = global_name(t)
                    if gg:
                        globals_writes[gg] += 1
        walk(node, v)

    collect_globals(ast["root"])

    for st in body:
        if st.get("type") != "AstStatAssign":
            continue
        tgt = st["vars"][0]
        if tgt.get("type") != "AstExprIndexExpr":
            continue
        if tgt["expr"].get("local", {}).get("name") != "atlasVmHandlers":
            continue
        idx = int(tgt["index"]["value"])
        fn = st["values"][0]
        l0, l1 = loc_lines(st["location"])
        comment = ""
        prev = lines[l0 - 2] if l0 >= 2 else ""
        if prev.startswith("-- "):
            comment = prev[3:].strip()

        rec = {
            "index": idx, "line_start": l0, "line_end": l1, "lines": l1 - l0 + 1,
            "purpose_comment": comment,
            "markers": collections.Counter(),
            "upvalues": collections.defaultdict(lambda: {
                "reads": 0, "writes": 0, "fields": collections.Counter(),
                "methods": collections.Counter(), "called": 0,
                "passed_as_up": 0}),
            "kconsts": set(), "subtables": set(), "closure_targets": [],
            "program_globals": collections.Counter(),
            "stub_loops": 0, "inline_functions": 0, "tforprep_sites": 0,
        }

        def v(n, p, rec=rec):
            t = n.get("type")
            if t == "AstExprFunction" and n is not fn:
                rec["inline_functions"] += 1
            if t == "AstStatWhile":
                cond = n["condition"]
                if cond.get("type") == "AstExprConstantBool" and cond.get("value") is True \
                        and not n["body"]["body"]:
                    rec["stub_loops"] += 1
            if t == "AstStatExpr":
                c = n["expr"]
                if c.get("type") == "AstExprCall" and c["func"].get("type") == "AstExprCall":
                    inner = c["func"]
                    ff = inner["func"]
                    if ff.get("type") == "AstExprIndexName" and global_name(ff["expr"]) == "coroutine" \
                            and ff["index"] == "wrap" and inner["args"] and global_name(inner["args"][0]) == "U":
                        rec["tforprep_sites"] += 1
            if t == "AstExprCall":
                f = n["func"]
                g = global_name(f)
                if g in ("__untranslated",):
                    kind = n["args"][0].get("value", "?") if n["args"] else "?"
                    rec["markers"]["untranslated:" + kind] += 1
                elif g in ("__badjump", "__missing", "__set", "__closure", "ref", "up", "val", "__vm"):
                    rec["markers"][g] += 1
                    if g == "__closure" and n["args"]:
                        a0 = n["args"][0]
                        tgt_txt = None
                        if a0.get("type") == "AstExprGlobal":
                            tgt_txt = a0["global"]
                        elif a0.get("type") == "AstExprIndexExpr":
                            base = a0["expr"].get("local", {}).get("name", "?")
                            key = a0["index"].get("value")
                            tgt_txt = "%s[%s]" % (base, json.dumps(key))
                        rec["closure_targets"].append(tgt_txt)
                    if g == "up" and n["args"]:
                        ug = global_name(n["args"][0])
                        if ug and UPVALUE_RE.match(ug):
                            rec["upvalues"][ug]["passed_as_up"] += 1
                elif f.get("type") == "AstExprIndexName" and global_name(f["expr"]) == "coroutine" \
                        and f["index"] == "wrap" and n["args"] and global_name(n["args"][0]) == "U":
                    rec["markers"]["coroutine.wrap(U)"] += 1
                # method / direct call on an upvalue
                if g and UPVALUE_RE.match(g):
                    rec["upvalues"][g]["called"] += 1
                if f.get("type") == "AstExprIndexName" and n.get("self"):
                    ug = global_name(f["expr"])
                    if ug and UPVALUE_RE.match(ug):
                        rec["upvalues"][ug]["methods"][f["index"]] += 1
            if t == "AstExprIndexName" and n.get("op") != ":":
                ug = global_name(n["expr"])
                if ug and UPVALUE_RE.match(ug):
                    rec["upvalues"][ug]["fields"][n["index"]] += 1
            g = global_name(n)
            if g:
                if UPVALUE_RE.match(g):
                    rec["upvalues"][g]["reads"] += 1
                elif KCONST_RE.match(g):
                    rec["kconsts"].add(g)
                else:
                    cls, _ = classify(g)
                    if cls == "program-global":
                        rec["program_globals"][g] += 1
            if t == "AstStatAssign":
                for tv in n["vars"]:
                    ug = global_name(tv)
                    if ug and UPVALUE_RE.match(ug):
                        rec["upvalues"][ug]["writes"] += 1
                        rec["upvalues"][ug]["reads"] -= 1  # target is visited as a read too
            if t == "AstExprIndexName" and n["index"].startswith("L"):
                base = n["expr"].get("local", {}).get("name", "")
                if base.startswith("atlasHandler") and base.endswith("Fns"):
                    rec["subtables"].add(base)

        walk(fn, v)
        handlers.append(rec)

    return handlers, globals_all, globals_writes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--luau-ast", required=True)
    ap.add_argument("--source", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    raw = subprocess.run([args.luau_ast, args.source], check=True,
                         stdout=subprocess.PIPE).stdout
    ast = json.loads(raw)
    with open(args.source, encoding="latin-1") as fh:
        lines = fh.read().split("\n")

    handlers, globals_all, globals_writes = analyse(ast, lines)
    os.makedirs(args.out, exist_ok=True)

    # handler inventory --------------------------------------------------
    marker_cols = ["coroutine.wrap(U)", "__vm", "__closure", "ref", "up", "val",
                   "untranslated:junk", "untranslated:badop", "untranslated:err:big expression",
                   "__badjump", "__missing", "__set"]
    with open(os.path.join(args.out, "handler-inventory.csv"), "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["index", "line_start", "line_end", "lines", "purpose_comment",
                    "upvalues_used", "upvalue_count", "max_upvalue_index", "writes_upvalues",
                    "inline_functions", "sub_function_table", "stub_infinite_loops", "tforprep_sites"]
                   + marker_cols + ["closure_targets", "unresolved_constants",
                                    "program_globals", "status"])
        for h in handlers:
            ups = sorted(h["upvalues"], key=lambda s: int(s[1:]))
            ups_valid = [u for u in ups if int(u[1:]) <= 53]
            m = h["markers"]
            defects = sum(m[k] for k in m if k.startswith("untranslated:") and k != "untranslated:junk") \
                + m["__badjump"] + m["__missing"] + h["stub_loops"]
            if h["stub_loops"] and h["lines"] <= 12:
                status = "stub (body not lifted)"
            elif defects:
                status = "lifter-failures"
            elif h["tforprep_sites"]:
                status = "needs-tforprep-repair"
            else:
                status = "structurally-complete"
            w.writerow([h["index"], h["line_start"], h["line_end"], h["lines"], h["purpose_comment"],
                        " ".join(ups), len(ups_valid),
                        max([int(u[1:]) for u in ups_valid] or [0]),
                        " ".join(u for u in ups if h["upvalues"][u]["writes"]),
                        h["inline_functions"], " ".join(sorted(h["subtables"])), h["stub_loops"], h["tforprep_sites"]]
                       + [m.get(k, 0) for k in marker_cols]
                       + [" | ".join(t for t in h["closure_targets"] if t),
                          " ".join(sorted(h["kconsts"])),
                          " ".join("%s(%d)" % kv for kv in sorted(h["program_globals"].items())),
                          status])

    # upvalue usage --------------------------------------------------------
    with open(os.path.join(args.out, "upvalue-usage.csv"), "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["handler", "upvalue", "reads", "writes", "called_directly",
                    "fields_read", "methods_called", "forwarded_with_up()"])
        for h in handlers:
            for u in sorted(h["upvalues"], key=lambda s: int(s[1:])):
                d = h["upvalues"][u]
                w.writerow([h["index"], u, d["reads"], d["writes"], d["called"],
                            " ".join("%s(%d)" % kv for kv in d["fields"].most_common(12)),
                            " ".join("%s(%d)" % kv for kv in d["methods"].most_common(12)),
                            d["passed_as_up"]])

    # global dependencies ------------------------------------------------
    with open(os.path.join(args.out, "global-dependencies.csv"), "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["name", "class", "references", "assignments", "meaning"])
        for name in sorted(globals_all, key=lambda n: (classify(n)[0], n)):
            cls, meaning = classify(name)
            w.writerow([name, cls, globals_all[name], globals_writes.get(name, 0), meaning])

    present = {h["index"] for h in handlers}
    hi = max(present)
    referenced = set()
    for h in handlers:
        for t in h["closure_targets"]:
            mm = re.match(r"atlasVmHandlers\[(\d+)\]", t or "")
            if mm:
                referenced.add(int(mm.group(1)))
    missing = [i for i in range(0, hi + 1) if i not in present]
    with open(os.path.join(args.out, "missing-prototypes.txt"), "w") as fh:
        fh.write("# Prototype indices 0..%d absent from Pass 5 (%d of %d)\n" % (hi, len(missing), hi + 1))
        fh.write("# '*' = referenced by a __closure() site inside Pass 5\n")
        for i in missing:
            fh.write("%d%s\n" % (i, " *" if i in referenced else ""))

    # summary ------------------------------------------------------------
    cls_counts = collections.Counter(classify(n)[0] for n in globals_all)
    tot = collections.Counter()
    for h in handlers:
        tot.update(h["markers"])
        tot["stub_loops"] += h["stub_loops"]
        tot["tforprep_sites"] += h["tforprep_sites"]
    status_counts = collections.Counter()
    with open(os.path.join(args.out, "handler-inventory.csv")) as fh:
        for row in csv.DictReader(fh):
            status_counts[row["status"]] += 1
    upvalue_max = max(int(u[1:]) for h in handlers for u in h["upvalues"] if int(u[1:]) <= 53)
    summary = {
        "handlers": len(handlers),
        "handler_index_range": [min(present), hi],
        "missing_prototypes": len(missing),
        "missing_but_referenced": sorted(referenced - present),
        "status_counts": dict(status_counts),
        "marker_totals": dict(tot),
        "free_name_classes": dict(cls_counts),
        "max_valid_upvalue_index": upvalue_max,
        "handlers_with_subtables": sum(1 for h in handlers if h["subtables"]),
        "program_globals": sorted(n for n in globals_all if classify(n)[0] == "program-global"),
        "lifter_defect_names": sorted(n for n in globals_all if classify(n)[0] == "lifter-defect"),
        "lifter_constants": sorted(n for n in globals_all if classify(n)[0] == "lifter-constant"),
    }
    with open(os.path.join(args.out, "summary.json"), "w") as fh:
        json.dump(summary, fh, indent=2, sort_keys=True)
        fh.write("\n")
    json.dump(summary, sys.stdout, indent=2, sort_keys=True)
    print()


if __name__ == "__main__":
    main()
