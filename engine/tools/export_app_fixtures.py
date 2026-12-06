"""Write the app's parity fixtures from the reference engine.

Run from engine/: .venv/bin/python tools/export_app_fixtures.py
Writes app/test/fixtures/*.json, app/test/fixtures/scans/*.json, app/assets/aruco_5x5_1000.json and app/lib/sheet/text_widths.dart.
Expected values for the app's tests come only from here, never by hand.
"""

from __future__ import annotations

import base64
import json
import random
import sys
from pathlib import Path

import cv2
import numpy as np

ENGINE = Path(__file__).resolve().parent.parent
APP = ENGINE.parent / "app"
sys.path.insert(0, str(ENGINE / "tests"))

from bubblelibre import layout  # noqa: E402
from bubblelibre.layout import LayoutError, layout_sheet  # noqa: E402
from bubblelibre.render import aruco_dictionary  # noqa: E402
from bubblelibre.scan import PX_PER_MM, crop_name, scan  # noqa: E402
from bubblelibre.synth import fill, photograph  # noqa: E402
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

# Half-page (format 2) specs, written as sheet_half-*.json next to the format-1 sheets.
HALF_SPECS = {
    "half-20abcd": {"id": 201, "name": "Half 20 A-D", "per_page": 2,
                    "sections": [{"type": "options", "options": 4, "count": 20}]},
    "half-50tf-4digits": {"id": 202, "name": "Half T/F", "per_page": 2, "student_id_digits": 4,
                          "sections": [{"type": "true_false", "count": 50}]},
    "half-mixed-letters": {"id": 203, "per_page": 2, "letters": True, "student_id_digits": 8,
                           "sections": [{"type": "true_false", "count": 10}, {"type": "options", "options": 5,
                                                                              "count": 10}]},
}

# Specs the layout refuses, with the engine's exact message (the app must say the same).
HALF = HALF_SPECS["half-20abcd"]
ERROR_SPECS = BAD_SPECS + [
    {**HALF, "per_page": bad} for bad in (0, 3, 8, "2", 2.0, True, None)
] + [
    {**HALF, "per_page": 4},
    {**HALF, "paper": "letter"},
    {**HALF, "letters": "junk"},
    {**HALF, "letters": None},
    {**{k: v for k, v in HALF.items() if k != "per_page"}, "letters": True},
    {**HALF, "per_page": 1, "letters": False},
    {**HALF, "sections": [{"type": "options", "options": 4, "count": 31}]},
    {"id": None, "sections": []},
    {**HALF, "student_id_digits": "6"},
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


def random_per_page_spec(rng: random.Random, i: int) -> dict:
    """A random spec laid out 1 or 2 per page (some 2 per page on Letter, some with a letters override)."""
    spec = random_spec(rng, i)
    per_page = rng.choice([1, 2, 2, 2])
    spec["sections"] = spec["sections"][:rng.randint(1, 2)]  # most specs would not fit a half page
    if per_page == 2:
        spec["per_page"] = 2
        if rng.random() < 0.3:
            spec["letters"] = rng.random() < 0.5
    elif rng.random() < 0.5:
        spec["per_page"] = 1
    return spec


def _beside(template: dict) -> bool:
    """Does any answer block start above the classic question area (beside the ID block)?"""
    return any(b["y_mm"] < layout.Y_TOP for b in template["blocks"] if b["type"] != "code")


def png_b64(gray: np.ndarray) -> str:
    ok, buf = cv2.imencode(".png", gray)
    assert ok
    return base64.b64encode(buf.tobytes()).decode()


def flag_crop(aligned: np.ndarray, q, cells) -> np.ndarray:
    """Close-up of the whole row of bubbles the flag is in, so the marks can be compared.

    A number or code (digit_columns), or a flag without cells, shows the whole question."""
    rows = sorted({r for r, _ in cells}) if cells and q.read_rule != "digit_columns" else slice(None)
    pts = q.centers[rows].reshape(-1, 2)
    pad = 4.0  # mm around the outermost bubble centres
    x0, y0 = ((pts.min(0) - pad) * PX_PER_MM).astype(int).clip(0)
    x1, y1 = ((pts.max(0) + pad) * PX_PER_MM).astype(int)
    return aligned[y0:y1, x0:x1]


def scan_fixtures(template: dict, name: str, seed: int) -> None:
    """Scan outputs of 3 synthetic photos of one sheet, with name and flag crops as PNG base64."""
    t = from_dict(template)
    rng = np.random.default_rng(seed)
    for k in range(3):
        filled = fill(t, rng, dpi=200, ink=("pencil", "pen")[k % 2], hard=True)
        res = scan(photograph(filled.image, rng, size=(2000, 2700)), t, keep_aligned=True)
        doc = res.to_dict()
        doc["name_crop_png"] = png_b64(crop_name(res, t))
        doc["flag_crops_png"] = {f.question_id: png_b64(flag_crop(res.aligned, t.question(f.question_id), f.cells))
                                 for f in res.flags}
        write(FIXTURES / "scans" / f"{name}-{k + 1}.json", doc)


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
        if spec.get("per_page", 1) > 1:  # kit specs; the app's half-page fixtures come from HALF_SPECS
            continue
        write(FIXTURES / f"sheet_{f.stem}.json", sheet_fixture(layout_sheet(spec), spec))
        if not f.stem.startswith("100-"):  # the paper-check sheets need no stub scans (the stub test pins 12)
            scan_fixtures(layout_sheet(spec), f.stem, spec["id"])
    write(FIXTURES / "sheet_spec-example.json", sheet_fixture(layout_sheet(SPEC), SPEC))
    sample = json.loads((ENGINE / "templates" / "sample-quiz.json").read_text())
    write(FIXTURES / "sheet_sample-quiz.json", sheet_fixture(sample))
    scan_fixtures(sample, "sample-quiz", 1)

    for spec in BAD_SPECS:
        try:
            layout_sheet(spec)
        except LayoutError:
            continue
        raise SystemExit(f"expected LayoutError for {spec}")
    write(FIXTURES / "bad_specs.json", BAD_SPECS)

    for name, spec in HALF_SPECS.items():
        write(FIXTURES / f"sheet_{name}.json", sheet_fixture(layout_sheet(spec), spec))
    errors = []
    for spec in ERROR_SPECS:
        try:
            layout_sheet(spec)
        except LayoutError as e:
            errors.append({"spec": spec, "error": str(e)})
            continue
        raise SystemExit(f"expected LayoutError for {spec}")
    write(FIXTURES / "layout_errors.json", errors)

    # Seeded random specs: each with the engine's template, or "error" when it raises LayoutError.
    rng, layouts = random.Random(2026), []
    for i in range(60):
        spec = random_spec(rng, i)
        try:
            layouts.append({"spec": spec, "template": layout_sheet(spec)})
        except LayoutError:
            layouts.append({"spec": spec, "error": True})
    # Then 20 more specs that only fit beside the ID block (the first 60 stay as they were, classic-first).
    rng2, extra = random.Random(2028), 0
    for i in range(100, 100000):
        if extra == 20:
            break
        spec = random_spec(rng2, i)
        try:
            layout._layout(spec, beside=False)
            continue
        except LayoutError:
            pass
        try:
            layouts.append({"spec": spec, "template": layout_sheet(spec)})
            extra += 1
        except LayoutError:
            pass  # too big for either layout
    n_beside = sum(1 for c in layouts if "template" in c and _beside(c["template"]))
    assert n_beside >= 0.2 * len(layouts), (n_beside, len(layouts))
    write(FIXTURES / "random_layouts.json", layouts)

    # Same, laid out 1 or 2 per page, with the engine's message when it raises.
    rng, layouts = random.Random(2027), []
    for i in range(80):
        spec = random_per_page_spec(rng, 1000 + i)
        try:
            layouts.append({"spec": spec, "template": layout_sheet(spec)})
        except LayoutError as e:
            layouts.append({"spec": spec, "error": str(e)})
    write(FIXTURES / "random_per_page_layouts.json", layouts)

    # Printed text widths, exact: Python's sum() of floats is compensated (3.12+), so the app must add them the
    # same way or a column can move by 0.01 mm after rounding.
    rng, texts = random.Random(2029), ["Fair", "Select all that apply", "Café", "Mathematics"]
    chars = sorted(layout.TEXT_WIDTHS["3.0"]) + ["日"]
    texts += ["".join(rng.choice(chars) for _ in range(rng.randint(1, 40))) for _ in range(300)]
    write(FIXTURES / "text_mm.json", [{"text": s, "size": size, "mm": layout._text_mm(s, size)}
                                      for s in texts for size in (2.8, 3.0)])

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
