#!/usr/bin/env python3
"""Build the integration map for the editable Atlas factories.

Outputs (both generated, never hand-edited):
  recovery-work/editable/INTEGRATION-MAP.md   human-readable map
  recovery-work/editable/factory-manifest.lua machine-readable facts used by
                                              the tests and the harness

Facts come from:
  * the generated editable/atlas-factories.lua (its AST, via luau-ast):
    parameters and how each is used (fields read/written, methods, calls),
    Cells, globals by category, calls to other factories, inner signature;
  * tools/build_editable_factories.py (spec descriptions, provenance,
    native-template evidence);
  * tests/fixtures/native_templates.luau (which natives the tests can build);
  * tests/test-editable.luau (hand-written differential scenarios);
  * pass5-loadspread.lua.txt (the only readable callers: lifted VM handlers)
    and data/handler-inventory.csv (handler purpose and status).

Usage:
  python3 -I build_integration_map.py --atlas ATLAS_DIR --luau-ast PATH [--check]
"""

import argparse
import collections
import csv
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile

STD = set(
    "table string math utf8 os pairs ipairs pcall error tostring tonumber select type "
    "setmetatable getmetatable unpack next print warn coroutine bit32 buffer rawget rawset "
    "rawequal rawlen assert xpcall newproxy typeof".split()
)
ROBLOX = {"workspace", "game", "Enum", "TweenInfo", "UDim2", "Vector2", "Color3", "Instance",
          "UserSettings", "task", "require"}
EXECUTOR = {"hookfunction", "isfunctionhooked", "restorefunction", "newcclosure",
            "setthreadidentity", "getthreadidentity", "setclipboard"}
ATLAS_GLOBALS = {
    "stopMovement": "Atlas global function; assigned by a missing prototype (SETGLOBAL exists in the interpreter, no readable assignment)",
    "removelinks": "Atlas global list; assigned by a missing prototype (SETGLOBAL exists in the interpreter, no readable assignment)",
    "current": "unresolved lifter name (no readable or native definition)",
}


def load_builder(here):
    sys.dont_write_bytecode = True  # keep tools/ free of __pycache__
    spec = importlib.util.spec_from_file_location(
        "build_editable_factories", os.path.join(here, "build_editable_factories.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


# --------------------------------------------------------------------------
# AST analysis
# --------------------------------------------------------------------------

def children(node):
    for k, v in node.items():
        if k == "location":
            continue
        if isinstance(v, dict) and "type" in v:
            yield v
        elif isinstance(v, list):
            for x in v:
                if isinstance(x, dict) and "type" in x:
                    yield x


def walk(node, parents, visit):
    visit(node, parents)
    parents.append(node)
    for c in children(node):
        walk(c, parents, visit)
    parents.pop()


def access_chain(node, parents):
    """From a local/global reference, follow .field / :method / [expr] upward.
    Returns (segments, top_node, parent_of_top)."""
    segs = []
    cur = node
    i = len(parents) - 1
    while i >= 0:
        p = parents[i]
        if p["type"] == "AstExprIndexName" and p["expr"] is cur:
            segs.append((p["op"], p["index"]))
            cur = p
            i -= 1
            continue
        if p["type"] == "AstExprIndexExpr" and p["expr"] is cur:
            segs.append(("[", None))
            cur = p
            i -= 1
            break
        break
    parent = parents[i] if i >= 0 else None
    return segs, cur, parent


def usage_of(node, parents):
    segs, top, parent = access_chain(node, parents)
    kind = "read"
    if parent is not None:
        if parent["type"] == "AstExprCall" and parent["func"] is top:
            kind = "call"
        elif parent["type"] in ("AstStatAssign",) and any(v is top for v in parent["vars"]):
            kind = "write"
        elif parent["type"] == "AstStatCompoundAssign" and parent["var"] is top:
            kind = "write"
    return segs, kind


def fmt_path(segs, limit=3):
    out = ""
    for op, name in segs[:limit]:
        if op == "[":
            out += "[]"
            break
        out += op + name
    if len(segs) > limit and segs[limit - 1][0] != "[":
        out += "..."
    return out


def analyse(ast, names):
    """Per top-level local function in `names`: parameter and global usage."""
    result = {}
    for stat in ast["root"]["body"]:
        if stat["type"] != "AstStatLocalFunction" or stat["name"]["name"] not in names:
            continue
        fname = stat["name"]["name"]
        func = stat["func"]
        params = [a["name"] for a in func["args"]]
        ploc = {a["location"]: a["name"] for a in func["args"]}
        inner = None
        body = func["body"]["body"]
        if body and body[0]["type"] == "AstStatReturn" and body[0]["list"] and \
                body[0]["list"][0]["type"] == "AstExprFunction":
            f = body[0]["list"][0]
            inner = ([a["name"] for a in f["args"]], f["vararg"])
        puse = {p: collections.defaultdict(set) for p in params}
        globs = collections.defaultdict(set)
        locals_called = set()

        def visit(node, parents):
            t = node["type"]
            if t == "AstExprLocal":
                loc = node["local"]["location"]
                if loc in ploc:
                    p = ploc[loc]
                    segs, kind = usage_of(node, parents)
                    if p.endswith("Cell") and segs and segs[0] == (".", "value"):
                        segs = segs[1:]
                        node_kind = kind
                    else:
                        node_kind = kind
                    path = fmt_path(segs)
                    if path == "" and node_kind == "read":
                        puse[p]["passed/compared"].add("")
                    elif node_kind == "call" and path.startswith(":"):
                        puse[p]["methods"].add(path[1:])
                    elif node_kind == "call" and path == "":
                        puse[p]["called"].add("")
                    elif node_kind == "call":
                        puse[p]["calls"].add(path)
                    elif node_kind == "write":
                        puse[p]["writes"].add(path or "(the Cell itself)")
                    else:
                        puse[p]["reads"].add(path)
                elif node["local"]["name"] in names and node["local"]["name"] != fname:
                    locals_called.add(node["local"]["name"])
            elif t == "AstExprGlobal":
                segs, kind = usage_of(node, parents)
                g = node["global"]
                if g in STD:
                    return
                path = g + fmt_path(segs, 4)
                globs[g].add(path + ("()" if kind == "call" else ""))

        walk(func, [], visit)
        result[fname] = dict(params=params, use=puse, globals=globs, calls=locals_called, inner=inner)
    return result


# --------------------------------------------------------------------------
# Inputs
# --------------------------------------------------------------------------

def pass5_callsites(atlas, p5names):
    lines = open(os.path.join(atlas, "pass5-loadspread.lua.txt"), "rb").read().decode("latin-1").split("\n")
    pat = re.compile(r"\b(%s)\(" % "|".join(sorted(p5names, key=len, reverse=True)))
    handler = None
    sites = collections.defaultdict(list)
    for no, line in enumerate(lines, 1):
        m = re.match(r"^atlasVmHandlers\[(\d+)\] = function", line)
        if m:
            handler = int(m.group(1))
            continue
        if no <= 481 or handler is None:
            continue
        for m in pat.finditer(line):
            sites[m.group(1)].append((handler, no, line.strip()))
    return sites


def handler_inventory(work):
    out = {}
    with open(os.path.join(work, "data", "handler-inventory.csv"), newline="") as f:
        for row in csv.DictReader(f):
            out[int(row["index"])] = (row["purpose_comment"], row["status"])
    return out


def fixture_keys(work):
    text = open(os.path.join(work, "tests", "fixtures", "native_templates.luau")).read()
    return set(int(k) for k in re.findall(r"\[(\d+)\] = \{", text))


def scenario_users(work):
    text = open(os.path.join(work, "harness", "integration.lua")).read()
    return set(re.findall(r"\bB\.(\w+)\(", text))


def unpaired_tests(work):
    text = open(os.path.join(work, "tests", "test-unpaired.luau")).read()
    return set(re.findall(r"\bF\.(\w+)\(", text))


def hand_tests(work):
    text = open(os.path.join(work, "tests", "test-editable.luau")).read()
    names = set(re.findall(r'differential\("(\w+)', text))
    for m in re.finditer(r'\{ "(\w+)", \d+, "(?:tableFirst|nameFirst)" \}', text):
        names.add(m.group(1))
    return names


# --------------------------------------------------------------------------

def build(atlas, luau_ast):
    work = os.path.join(atlas, "recovery-work")
    here = os.path.join(work, "tools")
    b = load_builder(here)
    text, patch_log, out = b.build(atlas)
    committed = open(os.path.join(work, "editable", "atlas-factories.lua"), "rb").read().decode("latin-1")
    if committed != text:
        raise SystemExit("editable/atlas-factories.lua is stale: run build_editable_factories.py first")
    specs, _ = b.parse_spec(os.path.join(work, "editable", "factory-spec.txt"))

    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "f.lua")
        open(path, "wb").write(committed.encode("latin-1"))
        ast = json.loads(subprocess.run([luau_ast, path], check=True, stdout=subprocess.PIPE).stdout)
    names = {o["name"] for o in out}
    info = analyse(ast, names)

    fixtures = fixture_keys(work)
    hand = hand_tests(work)
    scen = scenario_users(work)
    unpaired = unpaired_tests(work)
    inventory = handler_inventory(work)
    p5names = {p: o["name"] for o in out for p in o["p5"]}
    sites = pass5_callsites(atlas, set(p5names))
    patched = collections.Counter(n for n, _ in patch_log)

    facts = []
    for o in out:
        a = info[o["name"]]
        spec = specs[o["orig"]]
        nat = None
        for line in o["doc"]:
            m = re.search(r"native template \[(\d+)\] \((.*?)\), upvalues: (.*)$", line)
            if m:
                nat = dict(key=int(m.group(1)), evidence=m.group(2), usage=m.group(3))
        usage = {}
        if nat:
            for item in nat["usage"].split():
                if ":" in item:
                    i, k = item.split(":")
                    usage[int(i)] = k
        lazy = any(k == "lazy" for k in usage.values())
        generic = bool(nat) and not lazy and (nat["key"] in fixtures or nat["usage"] == "none")
        cats = collections.OrderedDict(roblox=[], executor=[], atlas=[], other=[])
        for g, paths in sorted(a["globals"].items()):
            bucket = "roblox" if g in ROBLOX else "executor" if g in EXECUTOR else \
                "atlas" if g in ATLAS_GLOBALS else "other"
            cats[bucket].extend(sorted(paths))
        if cats["other"]:
            raise SystemExit("%s: unclassified globals %s" % (o["name"], cats["other"]))
        callers = []
        for p5 in o["p5"]:
            for h, no, line in sites.get(p5, []):
                purpose, status = inventory.get(h, ("", "?"))
                callers.append(dict(handler=h, line=no, text=line, purpose=purpose, status=status, via=p5))
        if cats["atlas"]:
            level = "blocked"
        elif cats["executor"]:
            level = "executor-mocks"
        elif cats["roblox"]:
            level = "roblox-mocks"
        else:
            level = "plain-lua"
        verification = []
        if o["name"] in hand:
            verification.append("hand-written native differential")
        if generic:
            verification.append("generic native differential")
        if o["name"] in scen:
            verification.append("integration scenario (tests/test-integration.luau)")
        if o["name"] in unpaired:
            verification.append("behaviour test from source (tests/test-unpaired.luau)")
        if patched[o["name"]]:
            verification.append("patch-equivalence" if o["name"] in (
                "atlasHookQuestCompletionWebhook", "atlasHookHideParticles", "atlasSelectAmuletType") else
                "patched (see CHANGELOG)")
        verification.append("bytecode alpha check")
        facts.append(dict(
            name=o["name"], orig=[m[0] for m in o["members"]], line=o["members"][0][1],
            desc=" ".join(spec["desc"]), p5=o["p5"], params=a["params"],
            cells=[i + 1 for i, p in enumerate(a["params"]) if p in [spec["names"][c] for c in spec["cells"]]],
            native=nat, native_usage=usage, generic=generic, use=a["use"], globals=cats,
            calls=sorted(a["calls"]), inner=a["inner"], callers=callers, level=level,
            verification=verification, patches=patched[o["name"]],
        ))
    return facts


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------

LEVEL_TEXT = {
    "plain-lua": "uses no globals; runs given its parameters (plain values or test doubles)",
    "roblox-mocks": "also reads Roblox globals, so it needs Roblox doubles",
    "executor-mocks": "also calls executor functions (hookfunction, newcclosure, setthreadidentity, ...), so it needs executor doubles",
    "blocked": "reads an Atlas program global whose defining source is missing; runs only with a declared stand-in",
}


def param_role(use):
    parts = []
    for k in ("reads", "writes", "methods", "calls"):
        if use.get(k):
            vals = sorted(use[k])
            if k == "methods":
                parts.append("methods " + ", ".join("`:%s`" % v for v in vals))
            else:
                parts.append(k + " " + ", ".join("`%s`" % v if v else "itself" for v in vals))
    if use.get("called"):
        parts.append("called as a function")
    if use.get("passed/compared"):
        parts.append("passed on / compared")
    return "; ".join(parts) or "unused"


def shared_groups(facts):
    cells = collections.defaultdict(list)
    comps = collections.defaultdict(lambda: dict(users=[], methods=set(), reads=set(), writes=set(), called=False))
    for f in facts:
        for i, p in enumerate(f["params"], 1):
            u = f["use"][p]
            if i in f["cells"]:
                cells[p].append(f["name"])
            c = comps[p]
            c["users"].append(f["name"])
            c["methods"] |= {":" + m for m in u.get("methods", set())}
            c["methods"] |= {x + "()" for x in u.get("calls", set())}
            c["reads"] |= {r for r in u.get("reads", set()) if r}
            c["writes"] |= {w for w in u.get("writes", set()) if w}
            c["called"] |= bool(u.get("called"))
    return cells, comps


def render_md(facts):
    L = []
    w = L.append
    n = len(facts)
    gen = sum(1 for f in facts if f["generic"])
    hand = sum(1 for f in facts if "hand-written native differential" in f["verification"])
    w("# Atlas editable factories: integration map")
    w("")
    w("GENERATED by `recovery-work/tools/build_integration_map.py`; do not edit by hand.")
    w("Sources: `editable/atlas-factories.lua` (AST), `editable/factory-spec.txt`,")
    w("`tests/fixtures/native_templates.luau`, `tests/test-editable.luau`,")
    w("`pass5-loadspread.lua.txt` (readable callers) and `data/handler-inventory.csv`.")
    w("The same facts are emitted as `editable/factory-manifest.lua` for the tests and harness.")
    w("")
    w("## Summary")
    w("")
    w("| | Count |")
    w("| --- | --- |")
    w("| Factories (unique) | %d (from %d original functions) |" % (n, sum(len(f["orig"]) for f in facts)))
    w("| With a native counterpart in the working build | %d |" % sum(1 for f in facts if f["native"]))
    w("| Checked by the generic native differential (`tests/test-generic-differential.luau`) | %d |" % gen)
    w("| Checked by a hand-written native scenario (`tests/test-editable.luau`) | %d |" % hand)
    w("| Used in an integration scenario (`tests/test-integration.luau`) | %d |" % sum(1 for f in facts if any(v.startswith("integration") for v in f["verification"])))
    w("| No native counterpart | %d |" % sum(1 for f in facts if not f["native"]))
    w("| ... of which pinned by a behaviour test read off the source (`tests/test-unpaired.luau`) | %d |" % sum(1 for f in facts if not f["native"] and any(v.startswith("behaviour") for v in f["verification"])))
    w("| ... of which checked only by the bytecode alpha check (and patch-equivalence where patched) | %d |" % sum(1 for f in facts if not f["native"] and not any(v.startswith(("behaviour", "hand", "integration", "patch-eq")) for v in f["verification"])))
    w("| With a readable caller (lifted Pass 5 handler) | %d |" % sum(1 for f in facts if f["callers"]))
    for lvl in ("plain-lua", "roblox-mocks", "executor-mocks", "blocked"):
        w("| Independence: %s | %d |" % (LEVEL_TEXT[lvl], sum(1 for f in facts if f["level"] == lvl)))
    w("")
    w("\"Independence\" means the factory and the closure it returns can be executed outside")
    w("Atlas with the listed doubles. **No factory can run as part of Atlas from this source:**")
    w("the code that creates the objects they receive is missing (see INTEGRATION-STATUS.md).")
    w("")

    cells, comps = shared_groups(facts)
    w("## Shared Cells (state shared between closures)")
    w("")
    w("A Cell name used by several factories is the same captured variable when the caller")
    w("passes the same Cell (confirmed for the tab state by handler 236, which passes `u4`")
    w("to both `atlasCreateHoverFadeHandler` and `atlasSwitchSelectedTab`).")
    w("")
    w("| Cell | Factories |")
    w("| --- | --- |")
    for c, users in sorted(cells.items()):
        w("| `%s` | %s |" % (c, ", ".join("`%s`" % u for u in sorted(set(users)))))
    w("")
    w("## Helper-object contracts (inferred from use; implementations missing)")
    w("")
    w("These objects are created by missing Atlas code. The contract below is everything the")
    w("editable factories do with a parameter of that name, which is what a re-implementation")
    w("or a test double must provide. Only parameters used by 3+ factories are listed.")
    w("")
    w("| Parameter | Used by | Methods | Fields read | Fields written |")
    w("| --- | --- | --- | --- | --- |")
    for p, c in sorted(comps.items(), key=lambda kv: (-len(kv[1]["users"]), kv[0])):
        if len(c["users"]) < 3 or p.endswith("Cell"):
            continue
        meth = ", ".join("`%s`" % m for m in sorted(c["methods"])) or ("called" if c["called"] else "-")
        w("| `%s` | %d | %s | %s | %s |" % (
            p, len(c["users"]), meth,
            ", ".join("`%s`" % r for r in sorted(c["reads"])[:12]) or "-",
            ", ".join("`%s`" % r for r in sorted(c["writes"])[:8]) or "-"))
    w("")
    w("## Atlas globals the factories need")
    w("")
    for g, why in ATLAS_GLOBALS.items():
        users = [f["name"] for f in facts if any(x.startswith(g) for x in f["globals"]["atlas"])]
        w("* `%s`: %s. Used by %s." % (g, why, ", ".join("`%s`" % u for u in users) or "none"))
    w("")
    w("## Factories")
    w("")
    for f in facts:
        w("### `%s`" % f["name"])
        w("")
        w(f["desc"])
        w("")
        sig = "%s(%s)" % (f["name"], ", ".join(f["params"]))
        if f["inner"]:
            args, va = f["inner"]
            sig += " -> function(%s)" % ", ".join(args + (["..."] if va else []))
        w("* Signature: `%s`" % sig)
        orig = ", ".join(f["orig"])
        w("* Source: `original.lua.txt:%d` (%s)%s" % (
            f["line"], orig, "; Pass 4/5: " + ", ".join(f["p5"]) if f["p5"] else ""))
        if f["native"]:
            w("* Native counterpart: [%d] (%s), upvalues %s" % (f["native"]["key"], f["native"]["evidence"], f["native"]["usage"]))
        else:
            w("* Native counterpart: none identified")
        if f["params"]:
            w("* Parameters:")
            for i, p in enumerate(f["params"], 1):
                tag = "**Cell**" if i in f["cells"] else "value"
                nk = f["native_usage"].get(i)
                w("  * `%s` (%s%s): %s" % (p, tag, ", native %s" % nk if nk else "", param_role(f["use"][p])))
        for cat, label in (("roblox", "Roblox"), ("executor", "Executor"), ("atlas", "Atlas globals (missing)")):
            if f["globals"][cat]:
                w("* %s: %s" % (label, ", ".join("`%s`" % g for g in f["globals"][cat][:10]) + (" ..." if len(f["globals"][cat]) > 10 else "")))
        if f["calls"]:
            w("* Calls factories: %s" % ", ".join("`%s`" % c for c in f["calls"]))
        shared = sorted({u for i in f["cells"] for u in cells[f["params"][i - 1]] if u != f["name"]})
        if shared:
            w("* Shares Cells with: %s" % ", ".join("`%s`" % s for s in shared))
        if f["callers"]:
            for c in f["callers"][:4]:
                w("* Readable caller: handler %d (%s; %s), `pass5-loadspread.lua.txt:%d`: `%s`" % (
                    c["handler"], c["purpose"] or "no purpose comment", c["status"], c["line"], c["text"][:140]))
            if len(f["callers"]) > 4:
                w("* ... %d more call sites" % (len(f["callers"]) - 4))
        else:
            w("* Readable caller: **none** (the creating prototype is not in readable form)")
        w("* Independence: %s" % LEVEL_TEXT[f["level"]])
        w("* Verification: %s" % ", ".join(f["verification"]))
        missing = []
        if not f["callers"]:
            missing.append("which prototype creates this closure and with which arguments")
        else:
            missing.append("the calling handler cannot run (its parent prototypes and upvalues are missing)")
        objs = [p for i, p in enumerate(f["params"], 1)
                if f["use"][p].get("methods") or (f["use"][p].get("reads") and i not in f["cells"])]
        if objs:
            missing.append("the real objects for %s" % ", ".join("`%s`" % p for p in objs))
        if f["globals"]["atlas"]:
            missing.append("Atlas globals %s" % ", ".join(sorted({re.split(r"[.:\[(]", g)[0] for g in f["globals"]["atlas"]})))
        w("* Missing for real use: " + "; ".join(missing))
        w("")
    return "\n".join(L) + "\n"


def render_manifest(facts):
    L = ["-- GENERATED by recovery-work/tools/build_integration_map.py; do not edit.",
         "-- Per-factory facts for tests and the harness. See INTEGRATION-MAP.md.",
         "return {"]
    for f in facts:
        nat = f["native"]
        L.append("    {")
        L.append("        name = %s," % lua_str(f["name"]))
        L.append("        original = { %s }," % ", ".join(lua_str(o) for o in f["orig"]))
        L.append("        params = { %s }," % ", ".join(lua_str(p) for p in f["params"]))
        L.append("        cells = { %s }," % ", ".join(str(c) for c in f["cells"]))
        if nat:
            L.append("        native = { key = %d, usage = %s, evidence = %s }," % (
                nat["key"], lua_str(nat["usage"]), lua_str(nat["evidence"])))
        L.append("        generic = %s," % ("true" if f["generic"] else "false"))
        L.append("        level = %s," % lua_str(f["level"]))
        globs = sorted({re.split(r"[.:\[(]", g)[0] for c in f["globals"].values() for g in c})
        L.append("        globals = { %s }," % ", ".join(lua_str(g) for g in globs))
        L.append("        readableCallers = %d," % len(f["callers"]))
        L.append("    },")
    L.append("}")
    return "\n".join(L) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--atlas", required=True)
    ap.add_argument("--luau-ast", required=True)
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    atlas = os.path.abspath(a.atlas)
    facts = build(atlas, a.luau_ast)
    outputs = {
        os.path.join(atlas, "recovery-work", "editable", "INTEGRATION-MAP.md"): render_md(facts),
        os.path.join(atlas, "recovery-work", "editable", "factory-manifest.lua"): render_manifest(facts),
    }
    for path, text in outputs.items():
        if a.check:
            if open(path, encoding="utf-8").read() != text:
                print("FAIL  %s is stale" % os.path.basename(path))
                sys.exit(1)
            print("PASS  %s matches a fresh build" % os.path.basename(path))
        else:
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
            print("wrote %s" % path)


if __name__ == "__main__":
    main()
