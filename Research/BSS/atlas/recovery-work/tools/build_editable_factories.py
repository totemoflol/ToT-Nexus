#!/usr/bin/env python3
"""Build recovery-work/editable/atlas-factories.lua from readable source.

Input is only readable text that is already in the repository:

* original.lua.txt lines 1-3006: the 172 decompiled closure factories (and the
  lifter's varargs helper) that precede the VM handler table. Pass 3 deleted
  143 of them as dead code; they are real Atlas functions.
* pass5-loadspread.lua.txt lines 97-476: the 29 factories that survived into
  Pass 5, used only to carry their Pass 4 names over as aliases.
* recovery-work/reconstructed/atlas-native-templates.lua: only its comment
  annotations (native template key, upvalue cell/value usage, similarity),
  used as evidence in the generated doc headers.
* recovery-work/editable/factory-spec.txt: names, Cell parameters, patches.

Nothing here decodes, executes or inspects the VM payload or its buffer.

Steps: split the factories, merge exact duplicates (identical up to vNNN
names), rename every vNNN through the spec (the build fails on any name the
spec does not cover), turn spec-marked parameters into explicit Cells
(`x` -> `xCell.value`), apply the spec's documented patches (each must match
exactly once), and emit one module with doc headers and lookup tables.

Usage:
  python3 -I build_editable_factories.py --atlas ATLAS_DIR [--out FILE] [--check]
"""

import argparse
import collections
import os
import re
import sys

ORIGINAL_FACTORY_LINES = 3006  # line 3007 is `local v1068 = {}` (VM handler table)
PASS5_FACTORY_RANGE = (96, 481)  # 0-based slice of pass5-loadspread.lua.txt
VNAME = re.compile(r"\bv\d+\b")
STRING = re.compile(r'"(?:[^"\\\n]|\\.)*"')
KEYWORDS = set(
    "and break do else elseif end false for function if in local nil not or "
    "repeat return then true until while continue".split()
)


def read(path):
    with open(path, "rb") as f:
        return f.read().decode("latin-1")  # byte-preserving; re-encoded the same way


def split_functions(lines):
    """[(name, first_line_no, [lines])] for top-level `local function` blocks."""
    out, cur = [], None
    for no, line in enumerate(lines, 1):
        m = re.match(r"^local function (\w+)\(", line)
        if m:
            cur = [m.group(1), no, [line]]
            out.append(cur)
        elif cur is not None:
            cur[2].append(line)
    for f in out:
        while f[2] and f[2][-1].strip() == "":
            f[2].pop()
    return out


def normalise_vnames(text):
    names = {}

    def sub(m):
        names.setdefault(m.group(0), "x%d" % len(names))
        return names[m.group(0)]

    return VNAME.sub(sub, text)


def normalise_all_identifiers(text):
    names = {}
    text = STRING.sub("S", text)

    def sub(m):
        n = m.group(0)
        if n in KEYWORDS:
            return n
        names.setdefault(n, "x%d" % len(names))
        return names[n]

    return re.sub(r"(?<![.:\w])[A-Za-z_]\w*", sub, text)


def parse_spec(path):
    specs, order, cur, patch, mode = {}, [], None, None, None
    for raw in read(path).split("\n"):
        if mode in ("old", "new"):
            if raw == "===" and mode == "old":
                mode = "new"
                continue
            if raw == ">>>" and mode == "new":
                cur["patches"].append(patch)
                patch = dict(reason=patch["reason"], old=[], new=[])
                mode = None
                continue
            patch[mode].append(raw)
            continue
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("@"):
            orig, new = line[1:].split()
            cur = dict(orig=orig, name=new, desc=[], names={}, cells=[], patches=[], native=None)
            specs[orig] = cur
            order.append(orig)
        elif line.startswith("= "):
            cur["desc"].append(line[2:])
        elif line.startswith("native "):
            cur["native"] = line.split()[1]
        elif line.startswith("~ "):
            patch = dict(reason=line[2:], old=[], new=[])
        elif line == "<<<":
            if patch is None:
                raise SystemExit("spec: <<< without a preceding ~ reason in @" + cur["orig"])
            patch = dict(reason=patch["reason"], old=[], new=[])
            mode = "old"
        else:
            parts = line.split()
            if not VNAME.fullmatch(parts[0]) or len(parts) not in (2, 3):
                raise SystemExit("spec: bad line in @%s: %r" % (cur["orig"], raw))
            if parts[0] in cur["names"]:
                raise SystemExit("spec: %s named twice in @%s" % (parts[0], cur["orig"]))
            cur["names"][parts[0]] = parts[1]
            if len(parts) == 3:
                if parts[2] != "cell":
                    raise SystemExit("spec: unknown flag %r" % parts[2])
                cur["cells"].append(parts[0])
    return specs, order


def native_usage(path):
    """native key -> upvalue usage string, from the annotation comments."""
    return dict(re.findall(r"-- native template \[(\d+)\]\n--   CLOSURE convention: .*\n--   upvalues: (.*)\n", read(path)))


def native_evidence(path):
    """vNNN -> [(key, usage, similarity, ambiguous)] from the annotation comments."""
    text = read(path)
    ev = collections.defaultdict(list)
    for key, usage, cp in re.findall(
        r"-- native template \[(\d+)\]\n--   CLOSURE convention: .*\n--   upvalues: (.*)\n"
        r"--   decompiled counterpart: (.*)\n",
        text,
    ):
        sim = re.search(r"similarity ([0-9.]+)", cp)
        for name in re.findall(r"\b(v\d+) \(original", cp):
            ev[name].append((key, usage, sim.group(1) if sim else "?", "one of" in cp))
    return ev


def pass5_aliases(atlas):
    lines = read(os.path.join(atlas, "pass5-loadspread.lua.txt")).split("\n")
    lines = lines[PASS5_FACTORY_RANGE[0] : PASS5_FACTORY_RANGE[1]]
    out = []
    for name, _, body in split_functions(lines):
        body = [l for l in body if l.strip() != "atlasPaceUiBuild()"]
        while body and (body[-1].startswith("-- VM handler") or body[-1].startswith("local atlasVm")
                        or body[-1].startswith("-- Closure template") or not body[-1].strip()):
            body.pop()
        out.append((name, normalise_all_identifiers("\n".join(body))))
    return out


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def build(atlas, apply_patches=True, use_cells=True):
    work = os.path.join(atlas, "recovery-work")
    specs, order = parse_spec(os.path.join(work, "editable", "factory-spec.txt"))
    evidence = native_evidence(os.path.join(work, "reconstructed", "atlas-native-templates.lua"))
    usages = native_usage(os.path.join(work, "reconstructed", "atlas-native-templates.lua"))
    src = read(os.path.join(atlas, "original.lua.txt")).split("\n")[:ORIGINAL_FACTORY_LINES]
    assert src[-1] == "", "original.lua.txt layout changed (line 3006 should be blank)"

    groups = collections.OrderedDict()
    for f in split_functions(src):
        groups.setdefault(normalise_vnames("\n".join(f[2])), []).append(f)
    reps = {members[0][0]: members for members in groups.values()}
    if sorted(reps) != sorted(specs):
        missing = sorted(set(reps) - set(specs), key=lambda n: int(n[1:]))
        extra = sorted(set(specs) - set(reps))
        raise SystemExit("spec/factory mismatch: missing %s, unknown %s" % (missing, extra))
    if order != list(reps):
        raise SystemExit("spec entries must follow original.lua.txt order")
    rep_names = {orig: specs[orig]["name"] for orig in reps}

    p5 = pass5_aliases(atlas)
    by_norm = {}
    for members in reps.values():
        for name, _, body in members:
            by_norm.setdefault(normalise_all_identifiers("\n".join(body)), members[0][0])
    p5_by_rep = collections.defaultdict(list)
    for name, norm in p5:
        if norm not in by_norm:
            raise SystemExit("Pass 5 factory %s has no counterpart in original.lua.txt" % name)
        p5_by_rep[by_norm[norm]].append(name)

    used_names = set()
    out = []
    patch_log = []
    for orig, members in reps.items():
        spec = specs[orig]
        if spec["name"] in used_names:
            raise SystemExit("duplicate factory name " + spec["name"])
        used_names.add(spec["name"])
        name0, line0, body = members[0]
        text = "\n".join(body)
        for s in STRING.findall(text):
            if VNAME.search(s):
                raise SystemExit("string literal contains a vNNN token in %s: %s" % (orig, s))
        header = body[0]
        params = VNAME.findall(header.split("(", 1)[1])
        mapping = dict(spec["names"])
        for v in set(VNAME.findall(text)) - {orig}:
            if v in mapping:
                continue
            if v in rep_names:  # call to another factory (e.g. the varargs helper)
                mapping[v] = rep_names[v]
                continue
            raise SystemExit("%s: %s is not named in the spec" % (orig, v))
        unused = set(spec["names"]) - set(VNAME.findall(text))
        if unused:
            raise SystemExit("%s: spec names unknown identifiers %s" % (orig, sorted(unused)))
        for c in spec["cells"]:
            if c not in params:
                raise SystemExit("%s: cell %s is not a factory parameter" % (orig, c))
        # A new name must not capture an identifier the function already uses
        # (lifter-named locals such as `result`, globals such as `task`).
        existing = set(re.findall(r"(?<![.:\w])[A-Za-z_]\w*", STRING.sub('""', text))) - set(VNAME.findall(text))
        for v, n in mapping.items():
            if n in existing:
                raise SystemExit("%s: new name %r for %s collides with an existing identifier" % (orig, n, v))
        cells = set(spec["cells"]) if use_cells else set()

        renamed = [re.sub(r"^local function v\d+\(", "local function %s(" % spec["name"], header)]
        renamed[0] = VNAME.sub(lambda m: mapping[m.group(0)], renamed[0])
        for line in body[1:]:
            renamed.append(
                VNAME.sub(
                    lambda m: mapping[m.group(0)] + (".value" if m.group(0) in cells else ""),
                    line,
                )
            )
        text = "\n".join(renamed)
        for p in spec["patches"] if apply_patches else []:
            old, new = "\n".join(p["old"]), "\n".join(p["new"])
            n = text.count(old)
            if n != 1:
                raise SystemExit("%s: patch %r matches %d times" % (spec["name"], p["reason"], n))
            text = text.replace(old, new)
            patch_log.append((spec["name"], p["reason"]))
        for v in VNAME.findall(text):
            raise SystemExit("%s: %s survived renaming" % (spec["name"], v))

        ev = []
        for m in members:
            ev += evidence.get(m[0], [])
        ev.sort(key=lambda e: -float(e[2]) if e[2] != "?" else 0)
        if spec["native"] == "none":
            ev = []
        elif spec["native"]:
            if spec["native"] not in usages:
                raise SystemExit("%s: unknown native template %s" % (orig, spec["native"]))
            ev = [(spec["native"], usages[spec["native"]], "pinned", False)]
        usage = {}
        if ev:
            for item in ev[0][1].split():
                if ":" in item:
                    i, kind = item.split(":")
                    usage[int(i)] = kind

        doc = ["--[[ " + spec["name"]]
        for d in spec["desc"]:
            doc.append("    " + d)
        dup = ", ".join("%s (:%d)" % (n, l) for n, _, l in [(m[0], 0, m[1]) for m in members[1:]])
        doc.append("    source: original.lua.txt:%d (%s)%s" % (line0, name0, "; identical copies: " + dup if dup else ""))
        if p5_by_rep.get(orig):
            doc.append("    Pass 4/5 name(s): " + ", ".join(p5_by_rep[orig]))
        if ev:
            key, use, sim, amb = ev[0]
            if sim == "pinned":
                doc.append("    native template [%s] (pinned in spec; behaviour compared by the native differential tests), upvalues: %s" % (key, use))
            else:
                doc.append(
                    "    native template [%s] (similarity %s%s), upvalues: %s"
                    % (key, sim, ", shared by identical copies" if amb else "", use)
                )
        elif spec["native"] == "none":
            doc.append("    native template: none identified (similarity candidates rejected in spec)")
        else:
            doc.append("    native template: no evidence-backed match")
        if params:
            doc.append("    parameters:")
            width = max(len(mapping[p]) for p in params)
            for i, p in enumerate(params, 1):
                kind = "Cell" if p in cells else "    "
                native = ("[native: %s]" % usage[i]) if i in usage else ""
                doc.append((("      %-" + str(width) + "s  %s %s") % (mapping[p], kind, native)).rstrip())
        if spec["patches"]:
            doc.append("    patches: %d (see editable/CHANGELOG.md)" % len(spec["patches"]))
        doc.append("]]")
        out.append(dict(orig=orig, name=spec["name"], members=members, doc=doc, code=text,
                        p5=p5_by_rep.get(orig, []), cells=sorted(cells)))

    lines = []
    lines.append("--!nonstrict")
    lines.append("--" + "=" * 77)
    lines.append("-- Atlas closure factories: editable source")
    lines.append("--")
    lines.append("-- GENERATED by recovery-work/tools/build_editable_factories.py from")
    lines.append("-- original.lua.txt lines 1-%d and editable/factory-spec.txt." % ORIGINAL_FACTORY_LINES)
    lines.append("-- %d top-level functions, %d after merging identical copies; every" % (
        sum(len(o["members"]) for o in out), len(out)))
    lines.append("-- original vNNN name resolves through Factories.byOriginalName.")
    lines.append("--")
    lines.append("-- Each factory takes the values a closure captured and returns that")
    lines.append("-- closure. A parameter marked Cell must be a Cell (Factories.Cell.new):")
    lines.append("-- it is shared state that the closure writes, or reads after the caller")
    lines.append("-- changes it. The decompiler had turned those into plain parameters,")
    lines.append("-- which silently dropped the writes (recovery-work/docs/01 section 1.6).")
    lines.append("--")
    lines.append("-- This is a library, not a runnable Atlas: the code that creates these")
    lines.append("-- closures (UI library bootstrap, root prototype) is not in readable")
    lines.append("-- form in this repository. See editable/README.md.")
    lines.append("--" + "=" * 77)
    lines.append("")
    lines.append("local Factories = {}")
    lines.append("")
    lines.append("-- Shared mutable upvalue (one per captured variable the caller owns).")
    lines.append("local Cell = {}")
    lines.append("Cell.__index = Cell")
    lines.append("")
    lines.append("function Cell.new(value)")
    lines.append("    return setmetatable({ value = value }, Cell)")
    lines.append("end")
    lines.append("")
    lines.append("Factories.Cell = Cell")
    lines.append("")
    lines.append("-- Pass 5 load-spread hook: called once per UI element built by the")
    lines.append("-- UI-building factories. No-op by default (working-build behaviour); pass")
    lines.append("-- atlas-ui-pacer.lua's pace function to restore Pass 5's frame pacing.")
    lines.append("local onUiBuild = function() end")
    lines.append("")
    lines.append("function Factories.setUiBuildHook(hook)")
    lines.append("    onUiBuild = hook or function() end")
    lines.append("end")
    lines.append("")
    for o in out:
        lines.extend(o["doc"])
        lines.append(o["code"])
        lines.append("")
    lines.append("-- Public names")
    for o in out:
        lines.append("Factories.%s = %s" % (o["name"], o["name"]))
    lines.append("")
    lines.append("-- Every original.lua.txt name (identical copies included) -> factory")
    lines.append("Factories.byOriginalName = {")
    allnames = sorted(
        ((m[0], o["name"]) for o in out for m in o["members"]), key=lambda t: int(t[0][1:])
    )
    for v, n in allnames:
        lines.append("    %s = %s," % (v, n))
    lines.append("}")
    lines.append("")
    lines.append("-- Pass 4/5 names (pass5-loadspread.lua.txt) -> factory")
    lines.append("Factories.byPass5Name = {")
    for p5name, n in sorted((p, o["name"]) for o in out for p in o["p5"]):
        lines.append("    %s = %s," % (p5name, n))
    lines.append("}")
    lines.append("")
    lines.append("return Factories")
    lines.append("")
    return "\n".join(lines), patch_log, out


def verify_alpha(atlas, luau_compile):
    """Prove the renames are scope-correct: every renamed function (without
    Cells or patches) compiles to the same bytecode as its original text when
    debug information (all local/upvalue/function names) is stripped (-g0)."""
    import subprocess
    import tempfile

    _, _, out = build(atlas, apply_patches=False, use_cells=False)
    helper = [o for o in out if o["orig"] == "v1"][0]
    failures = 0
    with tempfile.TemporaryDirectory() as tmp:
        for o in out:
            original = "\n".join(o["members"][0][2])
            renamed = o["code"]
            # the varargs helper is referenced as an upvalue by one factory
            original = "local v1\n" + original + "\n"
            renamed = "local " + helper["name"] + "\n" + renamed + "\n"
            blobs = []
            for tag, text in (("a", original), ("b", renamed)):
                path = os.path.join(tmp, tag + ".lua")
                with open(path, "wb") as f:
                    f.write(text.encode("latin-1"))
                blobs.append(subprocess.run([luau_compile, "--binary", "-g0", path], check=True,
                                            stdout=subprocess.PIPE).stdout)
            if blobs[0] != blobs[1]:
                failures += 1
                print("FAIL  %s (%s): bytecode differs from the original text" % (o["name"], o["orig"]))
    if failures:
        sys.exit(1)
    print("PASS  all %d renamed factories compile to the original bytecode (debug names stripped)" % len(out))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--atlas", required=True)
    ap.add_argument("--out")
    ap.add_argument("--check", action="store_true", help="fail if --out differs from a fresh build")
    ap.add_argument("--unpatched", help="also write a variant without spec patches (for tests)")
    ap.add_argument("--decompiled", help="also write a variant without patches or Cells, i.e. the "
                    "decompiler's by-value semantics (control build for tests)")
    ap.add_argument("--verify-alpha", metavar="LUAU_COMPILE",
                    help="check that renaming preserved bytecode, using this luau-compile")
    a = ap.parse_args()
    if a.verify_alpha:
        verify_alpha(os.path.abspath(a.atlas), a.verify_alpha)
        return
    text, patch_log, out = build(os.path.abspath(a.atlas))
    if a.unpatched:
        with open(a.unpatched, "wb") as f:
            f.write(build(os.path.abspath(a.atlas), apply_patches=False)[0].encode("latin-1"))
    if a.decompiled:
        with open(a.decompiled, "wb") as f:
            f.write(build(os.path.abspath(a.atlas), apply_patches=False, use_cells=False)[0].encode("latin-1"))
    data = text.encode("latin-1")
    dest = a.out or os.path.join(a.atlas, "recovery-work", "editable", "atlas-factories.lua")
    if a.check:
        with open(dest, "rb") as f:
            if f.read() != data:
                print("FAIL  %s differs from a fresh build" % dest)
                sys.exit(1)
        print("PASS  %s matches a fresh build" % os.path.basename(dest))
        return
    with open(dest, "wb") as f:
        f.write(data)
    print("wrote %s: %d factories (%d originals), %d patches, %d Cell parameters" % (
        dest, len(out), sum(len(o["members"]) for o in out), len(patch_log),
        sum(len(specs_cells) for specs_cells in (o["cells"] for o in out))))


if __name__ == "__main__":
    main()
