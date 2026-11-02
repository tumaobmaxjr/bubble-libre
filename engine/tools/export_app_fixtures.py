"""Write the app's parity fixtures from the reference engine.

Run from engine/: .venv/bin/python tools/export_app_fixtures.py
Writes app/test/fixtures/*.json, app/assets/aruco_5x5_1000.json and app/lib/sheet/text_widths.dart.
Expected values for the app's tests come only from here, never by hand.
"""

from __future__ import annotations

import json
import random
import sys
from pathlib import Path

import cv2

ENGINE = Path(__file__).resolve().parent.parent
APP = ENGINE.parent / "app"
sys.path.insert(0, str(ENGINE / "tests"))

from bubblelibre import layout  # noqa: E402
from bubblelibre.layout import LayoutError, layout_sheet  # noqa: E402
from bubblelibre.render import aruco_dictionary  # noqa: E402
from bubblelibre.template import from_dict  # noqa: E402
from test_layout import SPEC  # noqa: E402  (the spec example of the engine plan)

FIXTURES = APP / "test" / "fixtures"

# Same bad specs as engine/tests/test_layout.py; each is checked to raise LayoutError below.
BAD_SPECS = [
    {"sections": []},
    {"id": 70000, "sections": []},
    {"id": 9, "sections": [{"type": "options", "options": 6, "count": 400}]},
    {**SPEC, "student_id_digits": 3},
    {**SPEC, "student_id_digits": 13},
]


def random_spec(rng: random.Random, i: int) -> dict:
    """A quiz spec with every section type, odd labels and both papers, for layout parity."""
    words = ["Clear", "Fair", "MMMM", "WWWWW", "Café", "naïve", "i", "Mathematics", "a/b", "$5", "日本"]
    sections = []
    for _ in range(rng.randint(1, 6)):
        kind = rng.choice(["options", "true_false", "multi_select", "ordinal_scale", "numerical", "matrix", "ranking"])
        if kind in ("options", "multi_select"):
            sections.append({"type": kind, "options": rng.randint(2, 7), "count": rng.randint(1, 40)})
        elif kind == "true_false":
            sections.append({"type": kind, "count": rng.randint(1, 40)})
        elif kind == "ordinal_scale":
            lo = rng.randint(0, 3)
            sections.append({"type": kind, "min": lo, "max": lo + rng.randint(1, 6), "count": rng.randint(1, 15)})
        elif kind == "numerical":
            sections.append({"type": kind, "digits": rng.randint(1, 6)})
        elif kind == "matrix":
            sections.append({"type": kind, "rows": rng.sample(words, rng.randint(1, 4)),
                             "columns": list(range(1, rng.randint(2, 7)))})
        else:
            sections.append({"type": kind, "items": rng.sample(words, rng.randint(2, 5))})
    return {"id": i, "name": f"Random {i}", "paper": rng.choice(["a4", "letter"]),
            "student_id_digits": rng.randint(4, 12), "sections": sections}


def sheet_fixture(template: dict, spec: dict | None = None) -> dict:
    t = from_dict(template)
    out = {} if spec is None else {"spec": spec}
    out["template"] = template
    out["expanded"] = [{"id": q.id, "centers": q.centers.tolist()} for q in t.questions]
    out["markers"] = {"squares": {str(c): sq.tolist() for c, sq in t.marker_squares_mm().items()},
                      "ids": {str(c): i for c, i in t.marker_ids().items()}}
    return out


def write(path: Path, doc) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, indent=1) + "\n")
    print("wrote", path.relative_to(ENGINE.parent))


def main() -> None:
    for f in sorted((ENGINE / "sheets").glob("*.json")):
        spec = json.loads(f.read_text())
        write(FIXTURES / f"sheet_{f.stem}.json", sheet_fixture(layout_sheet(spec), spec))
    write(FIXTURES / "sheet_spec-example.json", sheet_fixture(layout_sheet(SPEC), SPEC))
    sample = json.loads((ENGINE / "templates" / "sample-quiz.json").read_text())
    write(FIXTURES / "sheet_sample-quiz.json", sheet_fixture(sample))

    for spec in BAD_SPECS:
        try:
            layout_sheet(spec)
        except LayoutError:
            continue
        raise SystemExit(f"expected LayoutError for {spec}")
    write(FIXTURES / "bad_specs.json", BAD_SPECS)

    # Seeded random specs: each with the engine's template, or "error" when it raises LayoutError.
    rng, layouts = random.Random(2026), []
    for i in range(60):
        spec = random_spec(rng, i)
        try:
            layouts.append({"spec": spec, "template": layout_sheet(spec)})
        except LayoutError:
            layouts.append({"spec": spec, "error": True})
    write(FIXTURES / "random_layouts.json", layouts)

    # DICT_5X5_1000: the 5x5 inner bits of each marker, row by row, "1" = white.
    d = aruco_dictionary()
    bits = []
    for i in range(1000):
        img = cv2.aruco.generateImageMarker(d, i, 7)  # 1 px per cell, 1-cell black border
        bits.append("".join("1" if v > 127 else "0" for v in img[1:6, 1:6].ravel()))
    write(APP / "assets" / "aruco_5x5_1000.json", bits)

    # The layout's text width table, as a Dart constant: layoutSheet is synchronous and cannot
    # load an asset. app/test/sheet/layout_parity_test.dart checks it against the engine's JSON.
    dart = APP / "lib" / "sheet" / "text_widths.dart"
    dart.parent.mkdir(parents=True, exist_ok=True)
    dart.write_text(
        "// Generated by engine/tools/export_app_fixtures.py from engine/bubblelibre/text_widths.json.\n"
        "// Do not edit.\n\n"
        "const Map<String, Map<String, double>> textWidths = "
        + json.dumps(layout.TEXT_WIDTHS, indent=1).replace("$", "\\$") + ";\n")
    print("wrote", dart.relative_to(ENGINE.parent))


if __name__ == "__main__":
    main()
