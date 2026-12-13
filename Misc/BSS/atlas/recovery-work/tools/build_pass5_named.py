#!/usr/bin/env python3
"""Build named/pass5-named.lua: Pass 5 with evidence-identified variable names.

Pass 5 (pass5-loadspread.lua.txt) is NOT modified. This tool writes a new
file in which generic names are replaced where readable evidence gives them
one meaning:

  * handler upvalue slots `u1..u53`. Pass 5 says these are a shared pool:
    one slot means different things in different handlers. So each slot is
    named PER HANDLER (atlasVmHandlers[N] and everything nested in it),
    never file-wide;
  * generic locals (`scratchVal7`, `handlerInput1`, `Clone4`, ...) whose
    every assignment stores the same expression (usually one assignment;
    sometimes a repeated `record = options[name]`), so a single name cannot
    lie about a register that is reused for different values.

Evidence rules, strongest first (a conflict between rules leaves the name
generic and is logged):

  F  factory argument: passed as argument i of a factory whose editable
     counterpart names parameter i (editable/factory-spec.txt);
  C  helper contract: methods/fields used on it match exactly one Atlas
     helper (task manager :Add/:Get/:Cancel, notifier .Notify, TweenService
     :Create(.., TweenInfo..), local player :GetMouse/:IsInGroup);
  P  usage profile: every field/method the slot uses agrees on one role,
     and at least one of them belongs to that role alone. Roles and their
     fields come from how the editable factories use the parameter of that
     name (config, runtimeFlags, localPlayer, runService, ...);
  M  reviewed merge: different factory parameter names for one object in
     one handler, merged by hand (MERGES below, each with its reason);
  T  toggle input: the handler's first input `local x = ...` is the test of a
     top-level `if` whose then-branch calls :Get/:Add and whose else-branch
     calls :Cancel on the task-manager slot -> `enabled` (the same role as
     the `enabled` argument of the editable tracker factories);
  S  single assignment from a self-describing source:
     game:GetService("X") -> x, :FindFirstChild/:WaitForChild("Name") ->
     name, Instance.new / :Clone() followed by `.Name = "Text"` -> text,
     `obj.Field` / `obj["Field"]` -> field.

Every new name must be unused anywhere in the handler (no shadowing, no
capture). Every rename is a pure renaming; `--verify` re-parses both files
and checks alpha-equivalence:

  * the same AST shape and constants;
  * every local reference resolves to the corresponding declaration;
  * every global maps consistently and injectively within its handler.

The tool also writes named/pass5-renames.csv (handler, old, new, rule,
evidence).

Usage:
  python3 -I build_pass5_named.py --atlas ATLAS_DIR --luau-ast PATH [--check] [--verify]
"""

import argparse
import collections
import csv
import importlib.util
import io
import json
import os
import re
import subprocess
import sys
import tempfile

GENERIC_LOCAL = re.compile(r"^(scratch(?:Num|Text|Flag|Table|Fn|Val)\d+|handlerInput\d+|[Cc]lone\d+)$")
SLOT = re.compile(r"^u\d+$")
IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
# Roles a slot may be classified into by rule P: program-wide Atlas objects
# and Roblox services that the editable factories receive as parameters.
PROFILE_ROLES = [
    "config", "runtimeFlags", "detectionState", "trackedSets", "localPlayer", "runService",
    "gameModules", "hookRegistry", "tokenSets", "dupedTokenSets", "markSets", "mobTimers",
    "sessionStats", "notifier", "taskManager", "tweenService", "uiTemplates", "modalController",
    "logger",
]

# Rule M: when factory arguments give one object several parameter names in
# one handler, the set is merged ONLY if listed here with its reason.
MERGES = {
    frozenset({"clickedTabButton", "hoveredButton", "registryValue"}): (
        "tabButton", "handler 236 passes the same tab button to the hover, switch and section-registry factories"),
    frozenset({"buttonRegistry", "labelRegistry"}): (
        "elementRegistry", "handler 236 passes one registry to AddLabel and AddModal"),
    frozenset({"modalController", "notifier"}): (
        "uiLibrary", "the same object is used for .Notify and .Modal: the UI library"),
}

# Field names that hold functions (aliases of these name nothing useful).
FUNCTION_MEMBERS = {"Clone", "Destroy", "Connect", "Fire", "Wait", "find", "insert", "remove", "wait", "spawn", "delay", "new"}

# Rule K: a local assigned once from one of these library constructors or
# pure calls is named after the value it holds.
CONSTRUCTOR_NAMES = {
    ("TweenInfo", "new"): "tweenInfo",
    ("DateTime", "now"): "currentDateTime",
    ("coroutine", "wrap"): "wrappedFn",
    ("Vector3", "new"): "vector3Value",
    ("UDim2", "new"): "udim2Value",
    ("CFrame", "new"): "cframeValue",
    ("Color3", "fromRGB"): "colorValue",
    ("string", "lower"): "lowerText",
    ("string", "len"): "textLength",
    ("table", "concat"): "joinedText",
    ("os", "clock"): "clockTime",
}

LUA_KEYWORDS = set(
    "and break do else elseif end false for function if in local nil not or repeat return then true until while continue export type".split()
)


def load_builder(work):
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location(
        "build_editable_factories", os.path.join(work, "tools", "build_editable_factories.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def parse_ast(luau_ast, path):
    out = subprocess.run([luau_ast, path], check=True, stdout=subprocess.PIPE).stdout
    return json.loads(out)


def loc(node):
    a, b = node["location"].split(" - ")
    l1, c1 = map(int, a.split(","))
    l2, c2 = map(int, b.split(","))
    return l1, c1, l2, c2


def children(node):
    for k, v in node.items():
        if k in ("location", "local"):
            continue
        if isinstance(v, dict) and "type" in v:
            yield v
        elif isinstance(v, list):
            for x in v:
                if isinstance(x, dict) and "type" in x:
                    yield x


def walk(node, visit, parents=None):
    parents = [] if parents is None else parents
    visit(node, parents)
    parents.append(node)
    for c in children(node):
        walk(c, visit, parents)
    parents.pop()


def handlers(ast):
    """(index, AstExprFunction) for every `atlasVmHandlers[N] = function`."""
    for st in ast["root"]["body"]:
        if st["type"] != "AstStatAssign" or len(st["vars"]) != 1:
            continue
        v = st["vars"][0]
        if (v["type"] == "AstExprIndexExpr" and v["expr"]["type"] == "AstExprLocal"
                and v["expr"]["local"]["name"] == "atlasVmHandlers"
                and v["index"]["type"] == "AstExprConstantNumber"
                and st["values"][0]["type"] == "AstExprFunction"):
            yield int(v["index"]["value"]), st["values"][0], st


def decl_nodes(node):
    """AstLocal declarations introduced directly by this node."""
    t = node["type"]
    if t == "AstStatLocal":
        return node["vars"]
    if t == "AstExprFunction":
        return node["args"]
    if t == "AstStatFor":
        return [node["var"]]
    if t == "AstStatForIn":
        return node["vars"]
    if t == "AstStatLocalFunction":
        return [node["name"]]
    return []


class HandlerFacts:
    def __init__(self, index, func):
        self.index = index
        self.func = func
        self.slot_refs = collections.defaultdict(list)  # slot -> [locations]
        self.local_decl = {}  # decl location -> name
        self.local_refs = collections.defaultdict(list)  # decl location -> [ref locations]
        self.assign_count = collections.Counter()  # decl location -> assignments (decl init counts 1)
        self.rhs = collections.defaultdict(set)  # decl location -> normalised assigned expressions
        self.names_used = set()  # every identifier in the handler
        self.evidence = collections.defaultdict(list)  # key -> [(rule, name, why)]
        self.slot_methods = collections.defaultdict(collections.Counter)
        self.slot_dotcalls = collections.defaultdict(collections.Counter)
        self.slot_fields = collections.defaultdict(set)  # slot -> top-level fields/methods used
        self.single_init = {}  # decl location -> init expression node
        self.name_literal = {}  # decl location -> `.Name = "x"` literal
        self.called = set()  # decl locations of locals used as a call target
        self.multi = set()  # loop variables, parameters, compound-assigned locals


def normalise(expr):
    """An expression with positions removed (local identity kept), so two
    assignments of the same expression compare equal."""
    def strip(n):
        if isinstance(n, dict):
            if n.get("type") == "AstLocal":
                return {"local": n["location"]}
            return {k: strip(v) for k, v in n.items() if "ocation" not in k}
        if isinstance(n, list):
            return [strip(x) for x in n]
        return n
    return json.dumps(strip(expr), sort_keys=True)


def value_at(values, i):
    """The expression that target i of `a, b, c = values...` receives."""
    last = len(values) - 1
    if i < last or (i == last and values[i]["type"] not in ("AstExprCall", "AstExprVarargs")):
        return normalise(values[i])
    if values[last]["type"] in ("AstExprCall", "AstExprVarargs"):
        return normalise(values[last]) + "#result%d" % (i - last + 1)
    return "nil"


def single_valued(h, k):
    """True if every assignment to the local stores the same expression
    (one assignment, or a repeated identical one such as
    `record = options[name]`), so one name describes it. Loop variables,
    parameters, compound and multi-result assignments never qualify."""
    return (h.assign_count[k] >= 1 and k not in h.multi and len(h.rhs[k]) == 1
            and not next(iter(h.rhs[k])).startswith("<"))


def key_of_local(local):
    return ("local", local["location"])


def analyse(ast, factory_params, p5_names):
    facts = {}
    uses_tweeninfo = set()
    for index, func, stat in handlers(ast):
        h = HandlerFacts(index, func)
        facts[index] = h

        def visit(node, parents):
            t = node["type"]
            for d in decl_nodes(node):
                h.local_decl[d["location"]] = d["name"]
                h.names_used.add(d["name"])
            if t == "AstStatLocal":
                for i, d in enumerate(node["vars"]):
                    if node["values"]:
                        h.assign_count[d["location"]] += 1
                        h.rhs[d["location"]].add(value_at(node["values"], i))
                        if len(node["vars"]) == len(node["values"]):
                            h.single_init[d["location"]] = node["values"][i]
            elif t in ("AstStatFor", "AstStatForIn"):
                for d in decl_nodes(node):
                    h.assign_count[d["location"]] += 2  # loop variables are never single-assigned
                    h.multi.add(d["location"])
            elif t == "AstExprFunction":
                for d in node["args"]:
                    h.assign_count[d["location"]] += 2
                    h.multi.add(d["location"])
            elif t == "AstStatLocalFunction":
                h.assign_count[node["name"]["location"]] += 2
                h.multi.add(node["name"]["location"])
            elif t in ("AstStatAssign", "AstStatCompoundAssign"):
                targets = node["vars"] if t == "AstStatAssign" else [node["var"]]
                for i, v in enumerate(targets):
                    if v["type"] == "AstExprLocal":
                        k = v["local"]["location"]
                        h.assign_count[k] += 1 if t == "AstStatAssign" else 2
                        if t != "AstStatAssign":
                            h.multi.add(k)
                        if t == "AstStatAssign":
                            h.rhs[k].add(value_at(node["values"], i))
                            if len(node["vars"]) == len(node["values"]):
                                h.single_init.setdefault(k, node["values"][i])
                    # `x.Name = "Literal"`
                    if (t == "AstStatAssign" and v["type"] == "AstExprIndexName" and v["index"] == "Name"
                            and v["expr"]["type"] == "AstExprLocal" and i < len(node["values"])
                            and node["values"][i]["type"] == "AstExprConstantString"):
                        h.name_literal.setdefault(v["expr"]["local"]["location"], []).append(node["values"][i]["value"])
            elif t == "AstExprLocal":
                h.local_refs[node["local"]["location"]].append(node["location"])
                parent = parents[-1] if parents else None
                if parent and parent["type"] == "AstExprCall" and parent["func"] is node:
                    h.called.add(node["local"]["location"])
                h.names_used.add(node["local"]["name"])
            elif t == "AstExprGlobal":
                g = node["global"]
                h.names_used.add(g)
                if g == "TweenInfo":
                    uses_tweeninfo.add(index)
                if SLOT.match(g):
                    h.slot_refs[g].append(node["location"])
                    parent = parents[-1] if parents else None
                    if parent and parent["type"] == "AstExprIndexName" and parent["expr"] is node:
                        h.slot_fields[g].add(parent["index"])
                        grand = parents[-2] if len(parents) > 1 else None
                        if grand and grand["type"] == "AstExprCall" and grand["func"] is parent:
                            if parent["op"] == ":":
                                h.slot_methods[g][parent["index"]] += 1
                            else:
                                h.slot_dotcalls[g][parent["index"]] += 1
                        elif parent["op"] == ".":
                            # `local Add = u1.Add` then Add(u1, ...) (lifter method form)
                            h.slot_dotcalls[g]["." + parent["index"]] += 1
            if t == "AstExprCall" and node["func"]["type"] == "AstExprLocal" and node["func"]["local"]["name"] in p5_names:
                fname = node["func"]["local"]["name"]
                params = factory_params[p5_names[fname]]
                for i, arg in enumerate(node["args"]):
                    if i >= len(params):
                        break
                    name = params[i]
                    if name.endswith("Cell") and len(name) > 4:
                        name = name[:-4]
                    why = "argument %d of %s (editable %s)" % (i + 1, fname, p5_names[fname])
                    if arg["type"] == "AstExprGlobal" and SLOT.match(arg["global"]):
                        h.evidence[("slot", arg["global"])].append(("F", name, why))
                    elif arg["type"] == "AstExprLocal":
                        h.evidence[key_of_local(arg["local"])].append(("F", name, why))

        walk(func, visit)
        # Contract rules for slots.
        for slot in h.slot_refs:
            m = h.slot_methods[slot]
            d = h.slot_dotcalls[slot]
            used = set(k for k in m) | set(k.lstrip(".") for k in d)
            tm = used & {"Add", "Get", "Cancel"}
            if len(tm) >= 2:
                h.evidence[("slot", slot)].append(("C", "taskManager", "uses " + ", ".join(sorted(tm))))
            if "Notify" in d or ".Notify" in d:
                h.evidence[("slot", slot)].append(("C", "notifier", "calls .Notify"))
            if m.get("Create") and index in uses_tweeninfo:
                h.evidence[("slot", slot)].append(("C", "tweenService", "calls :Create with TweenInfo in the same handler"))
            if m.get("JSONEncode") or m.get("JSONDecode") or "JSONEncode" in used or "JSONDecode" in used:
                h.evidence[("slot", slot)].append(("C", "httpService", "uses JSONEncode/JSONDecode (HttpService API)"))
            if m.get("GetMouse") or m.get("IsInGroup"):
                h.evidence[("slot", slot)].append(("C", "localPlayer", "calls :" + ("GetMouse" if m.get("GetMouse") else "IsInGroup")))
        # Rule T: toggle input.
        body = func["body"]["body"]
        tm_slots = {k[1] for k, ev in h.evidence.items() if k[0] == "slot" and any(n == "taskManager" for _, n, _ in ev)}
        for st in body:
            if st["type"] == "AstStatLocal" and len(st["vars"]) == 1 and st["values"] and st["values"][0]["type"] == "AstExprVarargs":
                d = st["vars"][0]
                for st2 in body:
                    if (st2["type"] == "AstStatIf" and st2["condition"]["type"] == "AstExprLocal"
                            and st2["condition"]["local"]["location"] == d["location"] and st2.get("elsebody")
                            and calls_method(st2["thenbody"], {"Get", "Add"}, None)
                            and calls_method(st2["elsebody"], {"Cancel"}, tm_slots)):
                        h.evidence[("local", d["location"])].append(
                            ("T", "enabled", "first input; `if %s then` starts tasks (:Get/:Add), else :Cancel on the task manager" % d["name"]))
                break
    return facts


def calls_method(node, methods, on_slots):
    """True if the subtree calls obj:M(...) for M in methods (on one of
    on_slots, if given)."""
    found = []

    def visit(n, parents):
        if (n["type"] == "AstExprCall" and n["func"]["type"] == "AstExprIndexName" and n["func"]["op"] == ":"
                and n["func"]["index"] in methods):
            obj = n["func"]["expr"]
            if on_slots is None or (obj["type"] == "AstExprGlobal" and obj["global"] in on_slots):
                found.append(n)
    walk(node, visit)
    return bool(found)


def apply_profiles(facts, usage):
    """Rule P (see module doc). usage: parameter name -> Counter of top-level
    fields/methods, over ALL editable factory parameters. A field is
    distinctive for a role only if no other parameter name uses it."""
    users = collections.defaultdict(set)
    for param, fields in usage.items():
        for f in fields:
            users[f].add(param)
    for index, h in facts.items():
        for slot, fields in h.slot_fields.items():
            known = [f for f in fields if f in users]
            if not known:
                continue
            candidates = set.intersection(*(users[f] for f in known))
            if len(candidates) != 1:
                continue
            role = candidates.pop()
            if role not in PROFILE_ROLES:
                continue
            distinctive = sorted(f for f in known if users[f] == {role})
            if not distinctive or (len(distinctive) == 1 and usage[role][distinctive[0]] < 2):
                continue
            h.evidence[("slot", slot)].append(("P", role, "fields %s all fit %s; only %s uses %s in the editable factories"
                                               % (", ".join(sorted(known)), role, role, ", ".join(distinctive))))


def editable_profiles(work, luau_ast):
    """parameter name (Cell suffix dropped) -> Counter of the top-level
    fields/methods the editable factories use on it."""
    spec = importlib.util.spec_from_file_location("build_integration_map", os.path.join(work, "tools", "build_integration_map.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    ast = parse_ast(luau_ast, os.path.join(work, "editable", "atlas-factories.lua"))
    names = {st["name"]["name"] for st in ast["root"]["body"] if st["type"] == "AstStatLocalFunction"}
    info = m.analyse(ast, names)
    usage = collections.defaultdict(collections.Counter)
    for a in info.values():
        for p, use in a["use"].items():
            base = p[:-4] if p.endswith("Cell") else p
            for kind in ("reads", "writes", "calls", "methods"):
                for path in use.get(kind, ()):
                    top = re.split(r"[.:\[(]", path.lstrip(".:"))[0]
                    if top:
                        usage[base][top] += 1
    return usage


def camel(text):
    words = re.findall(r"[A-Za-z0-9]+", text)
    if not words:
        return None
    first = words[0]
    caps = re.match(r"[A-Z]+(?=[A-Z][a-z]|[0-9]|$)", first)  # UDim2 -> udim2, HTTPService -> httpService
    out = (first[:caps.end()].lower() + first[caps.end():]) if caps else first[0].lower() + first[1:]
    for w in words[1:]:
        out += w[0].upper() + w[1:]
    if not IDENT.match(out) or out in LUA_KEYWORDS:
        return None
    return out


def single_assignment_name(h, k):
    init = h.single_init.get(k)
    if init is None or not single_valued(h, k):
        return None
    if init["type"] == "AstExprCall" and init["func"]["type"] == "AstExprIndexName":
        f = init["func"]
        arg0 = init["args"][0] if init["args"] else None
        if f["index"] == "GetService" and f["op"] == ":" and arg0 and arg0["type"] == "AstExprConstantString":
            n = camel(arg0["value"])
            return n and (n, 'game:GetService("%s")' % arg0["value"])
        if f["index"] in ("FindFirstChild", "WaitForChild") and arg0 and arg0["type"] == "AstExprConstantString":
            n = camel(arg0["value"])
            return n and (n, ':%s("%s")' % (f["index"], arg0["value"]))
        if f["index"] == "Clone" and len(h.name_literal.get(k, [])) == 1:
            n = camel(h.name_literal[k][0])
            return n and (n, 'Clone() renamed .Name = "%s"' % h.name_literal[k][0])
    if init["type"] == "AstExprIndexName" and init["op"] == ".":
        if init["expr"]["type"] == "AstExprGlobal" and not SLOT.match(init["expr"]["global"]):
            # library member (`local f = task.wait`): name both parts
            n = camel(init["expr"]["global"] + " " + init["index"])
            return n and (n, "= %s.%s" % (init["expr"]["global"], init["index"]))
        if k in h.called or len(init["index"]) < 4 or init["index"] in FUNCTION_MEMBERS:
            return None  # method alias, or a name too short to describe anything
        n = camel(init["index"])
        return n and (n, "= <expr>.%s" % init["index"])
    if init["type"] == "AstExprIndexExpr" and init["index"]["type"] == "AstExprConstantString" and k not in h.called:
        n = camel(init["index"]["value"])
        return n and (n, '= <expr>["%s"]' % init["index"]["value"])
    if (init["type"] == "AstExprCall" and init["func"]["type"] == "AstExprIndexName"
            and init["func"]["op"] == "." and init["func"]["expr"]["type"] == "AstExprGlobal"):
        key = (init["func"]["expr"]["global"], init["func"]["index"])
        if key in CONSTRUCTOR_NAMES:
            return ("K", CONSTRUCTOR_NAMES[key], "= %s.%s(...)" % key)
    if (init["type"] == "AstExprCall" and init["func"]["type"] == "AstExprIndexName"
            and init["func"]["index"] == "new" and init["func"]["expr"]["type"] == "AstExprGlobal"
            and init["func"]["expr"]["global"] == "Instance" and len(h.name_literal.get(k, [])) == 1):
        n = camel(h.name_literal[k][0])
        return n and (n, 'Instance.new, .Name = "%s"' % h.name_literal[k][0])
    return None


def decide(facts, outer_names):
    """Returns {handler: {key: (newname, rule, why)}} and a list of skipped decisions."""
    decisions, skipped = {}, []
    for index, h in sorted(facts.items()):
        chosen = {}
        keys = set(h.evidence)
        for k in h.local_decl:
            if GENERIC_LOCAL.match(h.local_decl[k]):
                r = single_assignment_name(h, k)
                if r:
                    h.evidence[("local", k)].append(r if len(r) == 3 else ("S", r[0], r[1]))
                    keys.add(("local", k))
        for k in sorted(keys, key=str):
            if k[0] == "local":
                old = h.local_decl.get(k[1])
                if old is None or not GENERIC_LOCAL.match(old):
                    continue
                if not single_valued(h, k[1]):
                    skipped.append((index, old, "", "assigned %d different values (reused register)" % len(h.rhs[k[1]])))
                    continue
            else:
                old = k[1]
            names = {n for _, n, _ in h.evidence[k]}
            if len(names) > 1 and frozenset(names) in MERGES:
                merged, reason = MERGES[frozenset(names)]
                h.evidence[k].append(("M", merged, reason))
                names = {merged}
                h.evidence[k] = [e for e in h.evidence[k] if e[0] != "M" or e[1] == merged]
                rules = h.evidence[k]
                chosen[k] = (old, merged, "M", reason + " (" + "; ".join(sorted({w for r, _, w in rules if r != "M"})) + ")")
                continue
            if len(names) != 1:
                skipped.append((index, old, "|".join(sorted(names)), "conflicting evidence"))
                continue
            name = names.pop()
            rules = h.evidence[k]
            chosen[k] = (old, name, "".join(sorted({r for r, _, _ in rules})), "; ".join(sorted({w for _, _, w in rules})))
        # Rule A: a local that only ever holds a copy of a renamed slot.
        for k, lname in h.local_decl.items():
            if ("local", k) in chosen or not GENERIC_LOCAL.match(lname) or not single_valued(h, k):
                continue
            init = h.single_init.get(k)
            if init is None or init["type"] != "AstExprGlobal" or ("slot", init["global"]) not in chosen:
                continue
            base = chosen[("slot", init["global"])][1]
            chosen[("local", k)] = (lname, base + "Ref", "A", "only ever = %s (%s)" % (init["global"], base))
        # Names must be unique in the handler and unused by any identifier there.
        by_name = collections.defaultdict(list)
        for k, (old, name, rule, why) in chosen.items():
            by_name[name].append(k)
        final = {}
        for name, ks in by_name.items():
            if name in h.names_used or name in outer_names or name in LUA_KEYWORDS:
                for k in ks:
                    skipped.append((index, chosen[k][0], name, "name already used in this handler"))
                continue
            if len(ks) > 1:
                for k in ks:
                    skipped.append((index, chosen[k][0], name, "two variables would get the same name"))
                continue
            final[ks[0]] = chosen[ks[0]]
        if final:
            decisions[index] = final
    return decisions, skipped


def rewrite(raw_lines, facts, decisions, header):
    """Apply renames by exact (line, column) positions; add comment blocks."""
    edits = collections.defaultdict(list)  # line -> [(col, endcol, old, new)]

    def add(location, old, new):
        l1, c1, l2, c2 = loc({"location": location})
        assert l1 == l2 and c2 - c1 == len(old), (location, old)
        edits[l1].append((c1, c2, old, new))

    comments = {}
    for index, dec in decisions.items():
        h = facts[index]
        lines = []
        for k, (old, new, rule, why) in sorted(dec.items(), key=lambda kv: (kv[1][0] if kv[0][0] == "slot" else "~" + kv[1][0])):
            if k[0] == "slot":
                for location in h.slot_refs[old]:
                    add(location, old, new)
                lines.append("--   %s -> %s [%s] %s" % (old, new, rule, why))
            else:
                add(k[1], old, new)
                for location in h.local_refs[k[1]]:
                    add(location, old, new)
                lines.append("--   local %s -> %s [%s] %s" % (old, new, rule, why))
        comments[index] = lines
    out = []
    handler_start = {}
    for index, h in facts.items():
        # The handler statement begins on the line of `atlasVmHandlers[N] =`.
        handler_start[h.stat_line] = index
    for i, line in enumerate(raw_lines):
        if i in handler_start and handler_start[i] in comments:
            out.append(b"-- [named] handler %d:\n" % handler_start[i])
            for c in comments[handler_start[i]]:
                out.append(c.encode("latin-1") + b"\n")
        if i in edits:
            text = line
            for c1, c2, old, new in sorted(edits[i], reverse=True):
                assert text[c1:c2] == old.encode("latin-1"), (i + 1, text[c1:c2], old)
                text = text[:c1] + new.encode("latin-1") + text[c2:]
            out.append(text)
        else:
            out.append(line)
    return header + b"".join(out)


# --------------------------------------------------------------------------
# Verification: alpha-equivalence of two ASTs
# --------------------------------------------------------------------------

def verify(ast_old, ast_new):
    """Raise if ast_new is not a pure renaming of ast_old (see module doc)."""
    local_map = {}  # old decl location -> new decl location
    local_rev = {}
    global_maps = {}  # handler -> {old: new}

    def handler_of(stat):
        v = stat["vars"][0] if stat["type"] == "AstStatAssign" and stat["vars"] else None
        if (v and v["type"] == "AstExprIndexExpr" and v["expr"]["type"] == "AstExprLocal"
                and v["expr"]["local"]["name"] == "atlasVmHandlers"):
            return int(v["index"]["value"])
        return None

    def same(a, b, scope, path):
        if type(a) is not type(b):
            raise SystemExit("verify: type mismatch at %s" % path)
        if isinstance(a, list):
            if len(a) != len(b):
                raise SystemExit("verify: list length differs at %s" % path)
            for i, (x, y) in enumerate(zip(a, b)):
                same(x, y, scope, path + "[%d]" % i)
            return
        if not isinstance(a, dict):
            if a != b:
                raise SystemExit("verify: value differs at %s: %r vs %r" % (path, a, b))
            return
        if a.get("type") != b.get("type"):
            raise SystemExit("verify: node type %s vs %s at %s" % (a.get("type"), b.get("type"), path))
        t = a.get("type")
        if t == "AstLocal":
            la, lb = a["location"], b["location"]
            if la in local_map and local_map[la] != lb or lb in local_rev and local_rev[lb] != la:
                raise SystemExit("verify: local resolution changed at %s" % path)
            local_map[la], local_rev[lb] = lb, la
            return
        if t == "AstExprGlobal":
            m = global_maps.setdefault(scope, {})
            if scope is None and a["global"] != b["global"]:
                raise SystemExit("verify: global renamed outside a handler at %s" % path)
            if m.get(a["global"], b["global"]) != b["global"]:
                raise SystemExit("verify: global %s mapped inconsistently in handler %s" % (a["global"], scope))
            m[a["global"]] = b["global"]
            return
        for k in a:
            if "ocation" in k or k == "debugname":
                continue
            if k == "name" and t in ("AstLocal",):
                continue
            same(a[k], b.get(k), scope, path + "." + k)

    body_a, body_b = ast_old["root"]["body"], ast_new["root"]["body"]
    if len(body_a) != len(body_b):
        raise SystemExit("verify: different number of top-level statements")
    for i, (sa, sb) in enumerate(zip(body_a, body_b)):
        same(sa, sb, handler_of(sa), "body[%d]" % i)
    for scope, m in global_maps.items():
        if len(set(m.values())) != len(m):
            raise SystemExit("verify: two globals merged into one name in handler %s" % scope)
    renamed_globals = sum(1 for m in global_maps.values() for k, v in m.items() if k != v)
    return len(local_map), renamed_globals


# --------------------------------------------------------------------------

def build(atlas, luau_ast):
    work = os.path.join(atlas, "recovery-work")
    b = load_builder(work)
    _, _, out = b.build(atlas)
    specs, _ = b.parse_spec(os.path.join(work, "editable", "factory-spec.txt"))
    factory_params = {}
    p5_names = {}
    for o in out:
        spec = specs[o["orig"]]
        header = [m for m in o["code"].split("\n") if m.startswith("local function ")][0]
        params = re.findall(r"[A-Za-z_]\w*", header.split("(", 1)[1].split(")")[0])
        factory_params[o["name"]] = params
        for p in o["p5"]:
            p5_names[p] = o["name"]

    src_path = os.path.join(atlas, "pass5-loadspread.lua.txt")
    raw = open(src_path, "rb").read()
    ast = parse_ast(luau_ast, src_path)
    facts = analyse(ast, factory_params, p5_names)
    apply_profiles(facts, editable_profiles(work, luau_ast))
    for index, func, stat in handlers(ast):
        facts[index].stat_line = loc(stat)[0]
    # Top-level locals are visible in every handler: a new name equal to one
    # would capture the reference, so they are forbidden too.
    outer = set()
    for st in ast["root"]["body"]:
        for d in decl_nodes(st):
            outer.add(d["name"])
    decisions, skipped = decide(facts, outer)

    n_slot = sum(1 for d in decisions.values() for k in d if k[0] == "slot")
    n_local = sum(1 for d in decisions.values() for k in d if k[0] == "local")
    header = (
        "-- Atlas/BSS Pass 5 with identified names (GENERATED by\n"
        "--   recovery-work/tools/build_pass5_named.py; do not edit by hand).\n"
        "-- Source: pass5-loadspread.lua.txt, which is unchanged. This file is the\n"
        "-- same program with %d handler upvalue slots and %d generic locals renamed\n"
        "-- where readable evidence gives them a single meaning. Nothing else changed:\n"
        "-- no statement was added, removed or moved. The only additions are comment\n"
        "-- lines, one `-- [named] handler N:` block before each handler that lists\n"
        "-- its renames with the evidence rule:\n"
        "--   F = factory argument (editable/factory-spec.txt parameter name),\n"
        "--   C = helper contract (task manager, notifier, TweenService, HttpService,\n"
        "--       local player),\n"
        "--   P = usage profile shared with one editable-factory parameter role,\n"
        "--   M = reviewed merge of several factory parameter names,\n"
        "--   T = toggle input (first input gating task start / :Cancel),\n"
        "--   S = single assignment from GetService / FindFirstChild / WaitForChild,\n"
        "--       Instance.new / Clone followed by `.Name = \"...\"`, or a field read,\n"
        "--   K = single assignment from a library constructor or pure call\n"
        "--       (TweenInfo.new, DateTime.now, coroutine.wrap, string.lower, ...),\n"
        "--   A = local that only ever holds a copy of a renamed slot (<name>Ref).\n"
        "-- u1..u53 are renamed PER HANDLER: Pass 5's pool slots are the upvalues of\n"
        "-- each handler's closure, so the same slot gets different names in\n"
        "-- different handlers. Locals are renamed only if every assignment\n"
        "-- stores the same expression.\n"
        "-- Verified by AST alpha-equivalence against Pass 5 (run-tests.sh section 10).\n"
        "-- Static analysis only; this file has not been runtime-tested.\n\n"
    ) % (n_slot, n_local)
    lines = raw.split(b"\n")
    lines = [l + b"\n" for l in lines[:-1]] + ([lines[-1]] if lines[-1] else [])
    text = rewrite(lines, facts, decisions, header.encode("latin-1"))

    rows = io.StringIO()
    w = csv.writer(rows, lineterminator="\n")
    w.writerow(["handler", "kind", "old", "new", "rule", "evidence"])
    for index in sorted(decisions):
        for k, (old, new, rule, why) in sorted(decisions[index].items(), key=lambda kv: (kv[0][0], kv[1][0])):
            w.writerow([index, k[0], old, new, rule, why])
    w.writerow([])
    w.writerow(["# not renamed (evidence found but rejected)"])
    for index, old, name, why in sorted(skipped, key=lambda r: (r[0], r[1])):
        w.writerow([index, "skipped", old, name, "", why])
    return text, rows.getvalue(), (n_slot, n_local, len(skipped), len(decisions))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--atlas", required=True)
    ap.add_argument("--luau-ast", required=True)
    ap.add_argument("--check", action="store_true", help="fail if the committed outputs differ from a fresh build")
    ap.add_argument("--verify", action="store_true", help="prove the committed file is a pure renaming of Pass 5")
    ap.add_argument("--named", help="with --verify: check this file instead of named/pass5-named.lua")
    a = ap.parse_args()
    atlas = os.path.abspath(a.atlas)
    out_dir = os.path.join(atlas, "recovery-work", "named")
    lua_path = os.path.join(out_dir, "pass5-named.lua")
    csv_path = os.path.join(out_dir, "pass5-renames.csv")

    if a.verify:
        old = parse_ast(a.luau_ast, os.path.join(atlas, "pass5-loadspread.lua.txt"))
        new = parse_ast(a.luau_ast, a.named or lua_path)
        locals_, globals_ = verify(old, new)
        print("PASS  named/pass5-named.lua is alpha-equivalent to Pass 5 "
              "(%d local bindings preserved, %d per-handler slot renames consistent)" % (locals_, globals_))
        return

    text, rows, (n_slot, n_local, n_skip, n_handlers) = build(atlas, a.luau_ast)
    if a.check:
        for path, data in ((lua_path, text), (csv_path, rows.encode("utf-8"))):
            if open(path, "rb").read() != data:
                print("FAIL  %s is stale" % os.path.relpath(path, atlas))
                sys.exit(1)
            print("PASS  %s matches a fresh build" % os.path.relpath(path, atlas))
        return
    os.makedirs(out_dir, exist_ok=True)
    open(lua_path, "wb").write(text)
    open(csv_path, "w", encoding="utf-8").write(rows)
    print("wrote %s: %d slot renames, %d local renames in %d handlers; %d rejected"
          % (os.path.relpath(lua_path, atlas), n_slot, n_local, n_handlers, n_skip))


if __name__ == "__main__":
    main()
