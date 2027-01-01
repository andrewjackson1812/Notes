#!/usr/bin/env python3
"""Parse checks for gen_explorer_data.py. No DB2 CSVs or textures required.

Run: python3 tools/explorer_data/test_gen_explorer_data.py
"""
from __future__ import annotations

import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import gen_explorer_data as gen  # noqa: E402


def fail(msg):
    raise SystemExit("FAIL " + msg)


def main():
    shipped = gen.shipped_data_path()
    gen.self_check(shipped)

    text = open(shipped, encoding="utf-8").read()
    found, missed = gen.area_lines(text)
    if missed:
        fail("AREA_RE missed shipped area lines")
    if len(found) != 549:
        fail("parsed %d shipped area lines, expected 549" % len(found))

    by_id = {row["overlayID"]: row for row in found}
    undercity = by_id[228]
    timbermaw = by_id[850]
    if undercity["current"] != (463, 361, 320, 256):
        fail("Undercity shipped fields 9-12 %s" % (undercity["current"],))
    if timbermaw["current"] != (250, 106, 256, 288):
        fail("Timbermaw Hold shipped fields 9-12 %s" % (timbermaw["current"],))
    if gen.RECT_OVERRIDES[228]["rect"] != undercity["current"]:
        fail("Undercity override does not match shipped row")
    if gen.RECT_OVERRIDES[850]["rect"] != timbermaw["current"]:
        fail("Timbermaw Hold override does not match shipped row")

    empty = "local _, ns = ...\nns.ExplorerZones = {\n}\n"
    try:
        gen.require_area_lines("empty.lua", empty)
    except SystemExit as e:
        if "no area lines matched" not in str(e):
            fail("zero-match check raised the wrong error: %s" % e)
    else:
        fail("zero-match input did not fail")

    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "out.lua")
        centers = os.path.join(tmp, "centers.csv")
        data = os.path.join(tmp, "empty.lua")
        with open(data, "w", encoding="utf-8") as f:
            f.write(empty)
        try:
            gen.generate(type("Args", (), {
                "data": data,
                "src": tmp,
                "cache": tmp,
                "out": out,
                "centers": centers,
            })())
        except SystemExit:
            pass
        else:
            fail("generate wrote output for a file with zero area lines")
        if os.path.exists(out) or os.path.exists(centers):
            fail("generate wrote files after a zero-match input")

    print("test_gen_explorer_data: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
