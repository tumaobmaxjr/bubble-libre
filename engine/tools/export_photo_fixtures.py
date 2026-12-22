"""Write the phone engine's photo parity fixtures: app/test/fixtures/photos/<name>.jpg + <name>.json.

Run from engine/: .venv/bin/python tools/export_photo_fixtures.py FRAMES_DIR [LABELS_DIR]
or --refresh (same photos, new reference results) or --real-scans (adds the 2026-12-08 cases) or --sheen (adds
the pencil-sheen case, 2026-12-09) or --key-sheet (adds the key sheet and the thick-marker name, 2026-12-18).
FRAMES_DIR holds real video frames (`bubblelibre frames corpus/*.mp4 <dir>`; not in git), named
sNN-<phone>-<light>-fNNN.jpg; their labels are LABELS_DIR/sNN.json (default: FRAMES_DIR's parent).
Each <name>.json is the reference engine's `ScanResult.to_dict()` or {"error": "<ScanError text>"}, plus
"template" (the app fixture test/fixtures/sheet_<template>.json the photo is scanned against) and
"label" (the corpus or synthetic label). The reference scans the stored JPEG decoded like the CLI reads a
photo (color, EXIF orientation applied, then BGR2GRAY in scan), exactly what the phone engine gets.
"""

from __future__ import annotations

import copy
import io
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from bubblelibre.layout import layout_sheet
from bubblelibre.render import render, render_page
from bubblelibre.scan import (KEY_SQUARE_MM, ScanError, align, darkness_map, detect_markers, fit_page, locate_fourth, scan,
                              without_id)
from bubblelibre.synth import Distortion, draw_mark, fill, photograph
from bubblelibre.template import from_dict

ENGINE = Path(__file__).resolve().parent.parent
OUT = ENGINE.parent / "app" / "test" / "fixtures" / "photos"
SMOKE = "real-s02-lamp-f010"  # Task 1's smoke test photo: already committed, never rewritten
EXIF = "s03-myphone-window-f045"  # stored as a phone saves it: color, rotated, EXIF orientation 6
SYNTH_SEED = 2000
SYNTH_DPI = 300
# shortcut: small synthetic photos and lower JPEG quality keep the fixtures under 8 MB (desk noise
# does not compress); the reference scans the stored file, so parity is unaffected.
SYNTH_SIZE, SYNTH_QUALITY = (960, 1280), 70
BIG_SIZE, BIG_QUALITY = (4000, 3000), 50
GLARE_QUALITY = 50
MAX_BYTES = 8 * 1024 * 1024


def templates() -> dict[str, dict]:
    sheets = {f.stem: layout_sheet(json.loads(f.read_text())) for f in (ENGINE / "sheets").glob("*.json")}
    sheets["sample-quiz"] = json.loads((ENGINE / "templates" / "sample-quiz.json").read_text())
    return sheets


def reference(jpeg: bytes, template: dict) -> dict:
    img = cv2.imdecode(np.frombuffer(jpeg, np.uint8), cv2.IMREAD_COLOR)  # like cli.py's cv2.imread
    try:
        return scan(img, from_dict(template)).to_dict()
    except ScanError as e:
        return {"error": str(e)}


def encode(gray: np.ndarray, quality: int) -> bytes:
    ok, buf = cv2.imencode(".jpg", gray, [cv2.IMWRITE_JPEG_QUALITY, quality])
    assert ok
    return buf.tobytes()


def write(name: str, jpeg: bytes | None, doc: dict) -> None:
    if jpeg is not None:
        (OUT / f"{name}.jpg").write_bytes(jpeg)
    (OUT / f"{name}.json").write_text(json.dumps(doc, indent=1) + "\n")
    print(f"{name}: {doc.get('error') or 'read, %d flags' % len(doc['flags'])}")


def refusal_kind(error: str) -> str:
    if "corner squares" in error:
        return "corner"
    if "doesn't line up" in error:
        return "misaligned"
    return "other"


def spread(items: list, k: int) -> list:
    """k items evenly spaced through the list (deterministic, covers different videos)."""
    if len(items) <= k:
        return list(items)
    return [items[round(i * (len(items) - 1) / (k - 1))] for i in range(k)] if k > 1 else [items[len(items) // 2]]


def real_frames(frames: Path, labels: Path, sheets: dict) -> None:
    t = sheets["50-abcd"]  # the corpus kit sheet (corpus/template.json, id 1002)
    reads: dict[str, list] = {}
    refusals: dict[str, list] = {"corner": [], "misaligned": [], "other": []}
    for f in sorted(frames.glob("s*.jpg")):
        jpeg = encode(cv2.imread(str(f), cv2.IMREAD_GRAYSCALE), 85)
        doc = reference(jpeg, t)
        sid, _phone, light, frame = f.stem.split("-")
        name = f"real-{sid}-{light}-{frame}"
        if name == SMOKE:
            continue
        item = (name, jpeg, doc, labels / f"{sid}.json")
        if "error" in doc:
            refusals[refusal_kind(doc["error"])].append(item)
        else:
            reads.setdefault(f"{sid}-{light}", []).append(item)
    chosen = [items[len(items) // 2] for _, items in sorted(reads.items())]
    if len(chosen) != 15:
        raise SystemExit(f"expected a read frame from each of the 15 videos, got {len(chosen)}")
    other = spread(refusals["other"], 3)
    corner = spread(refusals["corner"], 3 + (3 - len(other)) // 2 + (3 - len(other)) % 2)
    misal = spread(refusals["misaligned"], 9 - len(other) - len(corner))
    chosen += corner + misal + other
    if len(chosen) != 24:
        raise SystemExit(f"expected 9 refused frames, got {len(chosen) - 15}")
    for name, jpeg, doc, label in chosen:
        write(name, jpeg, {**doc, "template": "50-abcd", "label": json.loads(label.read_text())})
    # a phone's own photo: color, pixels stored rotated 90 degrees counterclockwise, EXIF orientation 6 (turn
    # clockwise to view)
    sid, _phone, light, frame = EXIF.split("-")
    rgb = cv2.cvtColor(cv2.imread(str(frames / f"{EXIF}.jpg")), cv2.COLOR_BGR2RGB)
    exif = Image.Exif()
    exif[0x0112] = 6
    buf = io.BytesIO()
    Image.fromarray(np.rot90(rgb).copy()).save(buf, "JPEG", quality=85, exif=exif.tobytes())
    write(f"real-{sid}-{light}-{frame}-exif6", buf.getvalue(),
          {**reference(buf.getvalue(), t), "template": "50-abcd", "label": json.loads((labels / f"{sid}.json").read_text())})
    # the smoke-test photo is a parity photo too, scanned as stored
    jpeg = (OUT / f"{SMOKE}.jpg").read_bytes()
    write(SMOKE, None, {**reference(jpeg, t), "template": "50-abcd",
                        "label": json.loads((labels / "s02.json").read_text())})


def synthetic(sheets: dict) -> None:
    for i in range(9):
        seed = SYNTH_SEED + i
        name = ("sample-quiz", "50-abcd")[i % 2]
        t = from_dict(sheets[name])
        rng = np.random.default_rng(seed)
        ink = str(rng.choice(["pen", "pencil"]))
        filled = fill(t, rng, dpi=SYNTH_DPI, ink=ink, hard=True)
        big = i == 0  # a full-resolution phone photo, upside down
        photo = photograph(filled.image, rng, size=BIG_SIZE if big else SYNTH_SIZE, rotate180=True if big else None,
                           realism="hard", dpi=SYNTH_DPI)
        jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), BIG_QUALITY if big else SYNTH_QUALITY)
        label = {"responses": filled.labels, "expect_flags": sorted(filled.expect_flags), "ink": ink}
        write(f"synth-{seed}-{name}{'-4000x3000' if big else ''}", jpeg,
              {**reference(jpeg, sheets[name]), "template": name, "label": label})

    # two stacked sheets sharing top markers (engine/tests/test_markers.py): must be refused
    tA, tB = from_dict(sheets["20-abcd"]), from_dict(sheets["50-abcd"])
    A, B = render(tA, 200), render(tB, 200)
    rng = np.random.default_rng(SYNTH_SEED + 9)
    for q in ("q1", "q2", "q3"):
        draw_mark(A, tA.question(q).centers[0, 1], tA, 200, "pencil", rng)
    h, w = A.shape
    canvas = np.full((h + 300, w), 255, np.uint8)
    canvas[:h], canvas[300:] = B, A  # sheet A lies on sheet B, B's top edge still showing
    jpeg = encode(cv2.cvtColor(photograph(canvas, rng, size=SYNTH_SIZE), cv2.COLOR_BGR2GRAY), SYNTH_QUALITY)
    write(f"synth-{SYNTH_SEED + 9}-stacked", jpeg,
          {**reference(jpeg, sheets["20-abcd"]), "template": "20-abcd", "label": {"refuse": "two sheets"}})


def half_pages() -> None:
    """Half-page (format 2) photos: cut halves that read, and the uncut A4 page (render_page) and its mixes
    the phone must refuse like the reference (half-page sheets spec, "Uncut photos")."""
    name = "half-20abcd"
    doc = json.loads((OUT.parent / f"sheet_{name}.json").read_text())["template"]
    t = from_dict(doc)
    ppm = SYNTH_DPI / 25.4
    landscape = SYNTH_SIZE[::-1]

    def shot(seed: int, case: str, img: np.ndarray, label: dict, want: str, **kw) -> None:
        rng = np.random.default_rng(seed)
        photo = photograph(img, rng, dpi=SYNTH_DPI, **{"size": SYNTH_SIZE, "rotate180": False, **kw})
        jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), SYNTH_QUALITY)
        ref = reference(jpeg, doc)
        got = ref.get("error", "read")
        if not got.startswith(want):
            raise SystemExit(f"synth-{seed}-{case}: the reference says {got!r}, wanted {want!r}")
        write(f"synth-{seed}-{case}", jpeg, {**ref, "template": name, "label": label})

    def filled(seed: int):
        rng = np.random.default_rng(seed)
        ink = str(rng.choice(["pen", "pencil"]))
        f = fill(t, rng, dpi=SYNTH_DPI, ink=ink, hard=True)
        return f, {"responses": f.labels, "expect_flags": sorted(f.expect_flags), "ink": ink}

    def page_with(top: np.ndarray) -> np.ndarray:
        page = render_page(t, SYNTH_DPI)
        page[:top.shape[0]] = top
        return page

    seed = SYNTH_SEED + 100
    for i in range(3):  # cut halves; the last one upside down
        f, label = filled(seed + i)
        shot(seed + i, "half", f.image, label, "read", size=landscape, realism="hard", rotate180=i == 2)
    f, _ = filled(seed + 3)
    shot(seed + 3, "half-uncut", page_with(f.image), {"refuse": "uncut"}, "Cut the sheet in half first")
    page = page_with(f.image)
    for c, y_off in ((2, 0), (3, 0), (0, t.height_mm), (1, t.height_mm)):  # the middle markers lost to glare
        (x0, y0), (x1, y1) = t.marker_squares_mm()[c][0], t.marker_squares_mm()[c][2]
        page[int((y0 + y_off - 1) * ppm):int((y1 + y_off + 1) * ppm), int((x0 - 1) * ppm):int((x1 + 1) * ppm)] = 255
    shot(seed + 4, "half-outer-corners", page, {"refuse": "marker_fit"}, "the corner squares don't fit one sheet")
    pair = np.hstack([filled(seed + 5)[0].image, filled(seed + 6)[0].image])
    shot(seed + 7, "half-side-by-side", pair, {"refuse": "uncut"}, "Cut the sheet in half first", size=landscape)
    f, label = filled(seed + 8)
    crop = page_with(f.image)[:int((t.height_mm + 10) * ppm)]  # the top copy and 10 mm of the bottom one
    shot(seed + 8, "half-one-copy", crop, label, "read", size=landscape)


def real_scans(sheets: dict) -> None:
    """The cases of the real phone photos (ADR-0001/0005, 2026-12-08), synthetic so no student's page is committed:
    a blurred 4th square, a 5 mm bow, a question printed off the page field, a loop drawn wide of its bubble."""
    name = "50-abcd"
    doc = sheets[name]
    t = from_dict(doc)
    ppm = SYNTH_DPI / 25.4
    for seed, case in enumerate(("three-squares", "curl5", "off-field", "wide-loop"), SYNTH_SEED + 400):
        rng = np.random.default_rng(seed)
        printed = copy.deepcopy(t)
        if case == "off-field":
            printed.question("q7").centers[..., 1] += 1.5
        f = fill(printed, rng, dpi=SYNTH_DPI)
        img, d = f.image, Distortion()
        if case == "three-squares":
            (x0, y0), (x1, y1) = (t.marker_squares_mm()[1][[0, 2]] + [[-4, -4], [4, 4]]) * ppm
            part = img[int(y0):int(y1), int(x0):int(x1)]
            part[:] = cv2.GaussianBlur(part, (0, 0), 1.0 * ppm)
        if case == "curl5":
            d = Distortion(curl_mm=5.0)
        if case == "wide-loop":
            x, y = t.question("q3").centers[0, 0] * ppm
            cv2.circle(img, (round(x), round(y)), round(3.5 * ppm), 90, round(0.4 * ppm), cv2.LINE_AA)
        photo = photograph(img, rng, size=(1200, 1600), distortion=d, dpi=SYNTH_DPI, rotate180=False)
        jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), SYNTH_QUALITY)
        ref = reference(jpeg, doc)
        if "error" in ref:
            raise SystemExit(f"{case}: the reference refuses: {ref['error']}")
        label = {"responses": f.labels, "expect_flags": sorted(f.expect_flags)}
        write(f"synth-{seed}-{case}", jpeg,
              {**ref, "template": name, "label": label, "field": field_numbers(jpeg, doc)})


def sheen(sheets: dict) -> None:
    """Pencil sheen (ADR-0005, 2026-12-09): the ID shaded dark, every answer shining under a lamp (its ink kept at
    0.45, patchily), and an X. The reference used to refuse it ("most marks unclear"); it reads it now, per block."""
    name = "sample-quiz"
    t = from_dict(sheets[name])
    rng = np.random.default_rng(2300)
    img = render(t, SYNTH_DPI)
    for c, d in enumerate([0, 0, 5, 2, 0, 2]):
        draw_mark(img, t.question("student_id").centers[d, c], t, SYNTH_DPI, "pen", rng)
    responses = {"student_id": "005202"}
    for i in range(1, 21):
        col = int(rng.integers(4))
        before = img.copy()
        draw_mark(img, t.question(f"q{i}").centers[0, col], t, SYNTH_DPI, "pencil", rng)
        ink = before.astype(np.float32) - img.astype(np.float32)
        keep = 0.45 * rng.uniform(0.6, 1.0, img.shape).astype(np.float32)
        np.copyto(img, np.clip(before - ink * keep, 0, 255).astype(np.uint8), where=ink > 0)
        responses[f"q{i}"] = "ABCD"[col]
    ppm = SYNTH_DPI / 25.4
    x, y = t.question("q21").centers[0, 0]
    for a, b in (((x - 1.3, y - 1.3), (x + 1.3, y + 1.3)), ((x - 1.3, y + 1.3), (x + 1.3, y - 1.3))):
        cv2.line(img, (round(a[0] * ppm), round(a[1] * ppm)), (round(b[0] * ppm), round(b[1] * ppm)), 40,
                 max(1, round(0.6 * ppm)), cv2.LINE_AA)
    photo = photograph(img, rng, size=SYNTH_SIZE, dpi=SYNTH_DPI, shadow=False)
    jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), SYNTH_QUALITY)
    ref = reference(jpeg, sheets[name])
    assert "error" not in ref and ref["responses"]["student_id"] == "005202", ref
    assert "q21" in {f["question"] for f in ref["flags"]}, ref
    write("synth-2300-sheen", jpeg, {**ref, "template": name, "label": {
        "responses": {**responses, "q21": None}, "expect_flags": ["q21"]}})


def key_sheets(sheets: dict) -> None:
    """A key sheet, and a student's sheet whose name in thick marker is as solid as the key sheet's square: both
    engines must tell them apart the same way (spec 2026-12-18). The app's PDF is read in test/engine/key_sheet_test.dart."""
    name, ppm = "half-20abcd", SYNTH_DPI / 25.4
    doc = json.loads((OUT.parent / f"sheet_{name}.json").read_text())["template"]
    t = from_dict(doc)
    b, rng = t.name_box, np.random.default_rng(2500)
    for case, key in (("synth-2500-key-sheet", True), ("synth-2501-thick-name", False)):
        img = render(without_id(t) if key else t, SYNTH_DPI)
        if key:
            p = np.array([b.x, b.y + (b.h - KEY_SQUARE_MM) / 2]) * ppm
            cv2.rectangle(img, p.astype(int).tolist(), (p + KEY_SQUARE_MM * ppm).astype(int).tolist(), 0, -1)
        else:
            cv2.putText(img, "MWMW", (int(b.x * ppm), int((b.y + 8) * ppm)), 0, 1.8, 0, 13)
        responses = {} if key else {"student_id": ""}
        for q in t.questions:
            if q.id != "student_id":
                col = int(rng.integers(4))
                draw_mark(img, q.centers[0, col], t, SYNTH_DPI, "pen", rng)
                responses[q.id] = "ABCD"[col]
        photo = photograph(img, rng, size=SYNTH_SIZE, dpi=SYNTH_DPI, shadow=False)
        jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), SYNTH_QUALITY)
        ref = reference(jpeg, doc)
        assert ref.get("key_sheet", False) == key and ref["responses"] == responses, ref
        write(case, jpeg, {**ref, "template": name, "label": {"responses": responses, "expect_flags": [] if key else ["student_id"]}})


def field_numbers(jpeg: bytes, template: dict) -> dict:
    """What the phone's locate and page field must reproduce: the located square, the block margin, the residuals."""
    t = from_dict(template)
    gray = cv2.cvtColor(cv2.imdecode(np.frombuffer(jpeg, np.uint8), cv2.IMREAD_COLOR), cv2.COLOR_BGR2GRAY)
    found = detect_markers(gray)
    markers = locate_fourth(gray, found, {t.id: t})
    fit = fit_page(darkness_map(align(gray, t, markers)[0], t.bubble_d_mm), t)
    return {"decoded": len(found), "located": [np.round(c, 2).tolist() for _, c in markers[len(found):]],
            "margin": round(fit.margin, 4), "residual_mm": {q: round(r, 3) for q, r in fit.residual_mm.items()}}


def refresh() -> None:
    """Re-read every committed photo after an engine change: the same photos, the reference's new results."""
    sheets = templates()
    for path in sorted(OUT.glob("*.json")):
        doc = json.loads(path.read_text())
        name = doc["template"]
        app = OUT.parent / f"sheet_{name}.json"
        sheet = json.loads(app.read_text())["template"] if app.exists() else sheets[name]
        ref = reference(path.with_suffix(".jpg").read_bytes(), sheet)
        extra = {"field": field_numbers(path.with_suffix(".jpg").read_bytes(), sheet)} if "field" in doc else {}
        write(path.stem, None, {**ref, "template": name, "label": doc["label"], **extra})


def glare(sheets: dict) -> None:
    """A faint mark clipped to paper white by glare (ADR-0005, clipped highlights): Python refuses these photos
    for a retake and used to read the mark as a confident blank. The tools/letters_ab.py photo stream at 200 dpi."""
    half = json.loads((OUT.parent / "sheet_half-20abcd.json").read_text())["template"]
    # the last one in colour with a warm white balance: the grey clipped plateau sits ~10 levels under JPEG
    # overshoot, the red channel stays at the ceiling (the brightest-channel ceiling); then overexposed x2: black
    # markers and clipped margins like a white sheet, but the outlines' grey edges are lifted (MID_TONE)
    for name, doc, k, q, tint, gain in (("half-20abcd", half, 187, "q2", None, 1.0),
                                        ("50-abcd", sheets["50-abcd"], 183, "q25", None, 1.0),
                                        ("half-20abcd", half, 187, "q2", (0.75, 0.95, 1.0), 1.0),
                                        ("half-20abcd", half, 187, "q2", None, 2.0)):
        t = from_dict(doc)
        rng = np.random.default_rng([1, k])
        f = fill(t, rng, dpi=200, hard=True)
        photo = photograph(f.image, rng, size=(2000, 1500), realism="hard", dpi=200, exposure=gain,
                           **({"tint": tint} if tint else {}))
        jpeg = (cv2.imencode(".jpg", photo, [cv2.IMWRITE_JPEG_QUALITY, GLARE_QUALITY])[1].tobytes() if tint
                else encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), GLARE_QUALITY))
        ref = reference(jpeg, doc)
        if not ref.get("error", "").startswith("photo too unclear"):
            raise SystemExit(f"glare {name} {q}: the reference does not refuse it")
        write(f"synth-1-{k}-{name}-glare{'-warm' if tint else ''}{'-x2' if gain != 1.0 else ''}", jpeg, {**ref, "template": name, "label": {
            "responses": f.labels, "expect_flags": sorted(f.expect_flags), "faint_in_glare": q}})


def strokes(sheets: dict) -> None:
    """A pen line through a blank bubble (single and multi-select) and a row with every bubble shaded: the
    reference flags the lines and reads the row (ADR-0005, 2026-12-06), and the phone must too. Also bubbles
    circled inside the outline on single-choice, multi-select and ID rows, and one shaded around a white middle:
    the reference flags them (`circled`, ADR-0005, 2026-12-07). And a pen X, a tick and a loop round the
    outside of an outline: `stroke`, `stroke` and `circled` (ADR-0005, 2026-12-07, the owner's call on X marks)."""
    name = "sample-quiz"
    t = from_dict(sheets[name])
    rng = np.random.default_rng(2200)
    img, ppm = render(t, SYNTH_DPI), SYNTH_DPI / 25.4
    for c in range(5):
        draw_mark(img, t.question("q32").centers[0, c], t, SYNTH_DPI, "pencil", rng)
    draw_mark(img, t.question("q31").centers[0, 2], t, SYNTH_DPI, "pencil", rng)
    for qid, col in (("q31", 0), ("q1", 1)):  # lines ending in the gaps beside the bubble
        x, y = t.question(qid).centers[0, col]
        cv2.line(img, (int((x - 3.2) * ppm), int(y * ppm)), (int((x + 3.2) * ppm), int(y * ppm)), 40,
                 max(1, int(0.8 * ppm)), cv2.LINE_AA)
    for c, d in enumerate([1, 2, 3, 4, 5]):
        draw_mark(img, t.question("student_id").centers[d, c], t, SYNTH_DPI, "pencil", rng)
    draw_mark(img, t.question("q33").centers[0, 3], t, SYNTH_DPI, "pencil", rng)
    for (qid, r, c), (r_mm, w_mm) in {("q3", 0, 1): (1.75, 0.35), ("q33", 0, 1): (1.95, 0.35),
                                      ("student_id", 7, 5): (1.75, 0.35), ("q4", 0, 2): (1.6, 1.0)}.items():
        x, y = t.question(qid).centers[r, c]  # the last one shaded around a 2.2 mm white middle
        cv2.circle(img, (round(x * ppm * 16), round(y * ppm * 16)), round(r_mm * ppm * 16), 60,
                   max(1, round(w_mm * ppm)), cv2.LINE_AA, 4)
    f16 = lambda p: (round(p[0] * ppm * 16), round(p[1] * ppm * 16))  # noqa: E731
    (x, y), (u, v) = t.question("q5").centers[0, 1], t.question("q6").centers[0, 2]
    for a, b in [((x - 1.3, y - 1.3), (x + 1.3, y + 1.3)), ((x - 1.3, y + 1.3), (x + 1.3, y - 1.3)),  # an X
                 ((u - 1.4, v), (u - 0.4, v + 1.2)), ((u - 0.4, v + 1.2), (u + 1.6, v - 1.5))]:  # a tick
        cv2.line(img, f16(a), f16(b), 40, max(1, round(0.6 * ppm)), cv2.LINE_AA, 4)
    cv2.circle(img, f16(t.question("q7").centers[0, 3]), round(2.9 * ppm * 16), 60, max(1, round(0.35 * ppm)),
               cv2.LINE_AA, 4)
    photo = photograph(img, rng, size=SYNTH_SIZE, realism="hard", dpi=SYNTH_DPI, shadow=False)
    jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), SYNTH_QUALITY)
    ref = reference(jpeg, sheets[name])
    reasons = {f["question"]: f["reason"] for f in ref["flags"]}
    assert {"q1", "q31", "q3", "q4", "q33", "student_id"} <= set(reasons) and reasons["q3"] == "circled", ref
    assert [reasons[q] for q in ("q1", "q4", "q5", "q6", "q7")] == ["stroke", "circled", "stroke", "stroke", "circled"], ref
    assert ref["responses"]["q32"] == list("ABCDE"), ref
    write("synth-2200-strokes", jpeg, {**ref, "template": name, "label": {
        "responses": {"q1": None, "q31": ["C"], "q32": list("ABCDE"), "q3": "B", "q4": "C", "q33": ["B", "D"],
                      "student_id": "123457", "q5": None, "q6": None, "q7": "D"},
        "expect_flags": ["q1", "q3", "q31", "q33", "q4", "q5", "q6", "q7", "student_id"]}})


def full_sensor(sheets: dict) -> None:
    """The size the camera now takes (ResolutionPreset.max on the Realme RMX3393): a 4096x3072 portrait photo."""
    seed, name = SYNTH_SEED + 300, "50-abcd"
    rng = np.random.default_rng(seed)
    filled = fill(from_dict(sheets[name]), rng, dpi=SYNTH_DPI, ink="pencil", hard=True)
    photo = photograph(filled.image, rng, size=(3072, 4096), rotate180=False, realism="hard", dpi=SYNTH_DPI,
                       distortion=Distortion(curl_mm=2.0, lens_k=0.01, sheet_px=2800))
    jpeg = encode(cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), BIG_QUALITY)
    ref = reference(jpeg, sheets[name])
    assert "error" not in ref, ref
    write(f"synth-{seed}-{name}-4096x3072", jpeg, {**ref, "template": name, "label": {
        "responses": filled.labels, "expect_flags": sorted(filled.expect_flags), "ink": "pencil"}})


def main() -> None:
    if sys.argv[1:] == ["--refresh"]:
        return refresh()
    if sys.argv[1:] == ["--real-scans"]:
        return real_scans(templates())
    if sys.argv[1:] == ["--sheen"]:
        return sheen(templates())
    if sys.argv[1:] == ["--key-sheet"]:
        return key_sheets(templates())
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    frames = Path(sys.argv[1])
    labels = Path(sys.argv[2]) if len(sys.argv) == 3 else frames.parent
    OUT.mkdir(parents=True, exist_ok=True)
    for f in OUT.iterdir():
        if f.stem != SMOKE or f.suffix != ".jpg":
            f.unlink()
    sheets = templates()
    real_frames(frames, labels, sheets)
    synthetic(sheets)
    half_pages()
    glare(sheets)
    strokes(sheets)
    full_sensor(sheets)
    real_scans(sheets)
    sheen(sheets)
    total = sum(f.stat().st_size for f in OUT.iterdir())
    print(f"{total / 1e6:.2f} MB in {OUT}")
    if total > MAX_BYTES:
        raise SystemExit("photo fixtures are over 8 MB")


if __name__ == "__main__":
    main()
