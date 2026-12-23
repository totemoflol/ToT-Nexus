#!/usr/bin/env python3
"""Verify that atlas-pass6-annotated.lua adds comment lines only.

Removes every line starting with '-- [pass6]' and compares the remainder with
pass5-loadspread.lua.txt byte-for-byte.

Usage: python3 -I verify_pass6.py PASS5 PASS6
"""
import sys

pass5 = open(sys.argv[1], "rb").read()
pass6 = open(sys.argv[2], "rb").read()
kept = [l for l in pass6.split(b"\n") if not l.startswith(b"-- [pass6]")]
added = pass6.count(b"\n") + 1 - len(kept)
if b"\n".join(kept) != pass5:
    print("FAIL  pass6 minus '-- [pass6]' lines differs from Pass 5")
    sys.exit(1)
print("PASS  pass6 = Pass 5 + %d comment lines (byte-identical after stripping)" % added)
