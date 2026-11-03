"""Write the phone engine's photo parity fixtures: app/test/fixtures/photos/<name>.jpg + <name>.json.

Run from engine/: .venv/bin/python tools/export_photo_fixtures.py FRAMES_DIR [LABELS_DIR]
FRAMES_DIR holds real video frames (`bubblelibre frames corpus/*.mp4 <dir>`; not in git), named
sNN-<phone>-<light>-fNNN.jpg; their labels are LABELS_DIR/sNN.json (default: FRAMES_DIR's parent).
Each <name>.json is the reference engine's `ScanResult.to_dict()` or {"error": "<ScanError text>"}, plus
"template" (the app fixture test/fixtures/sheet_<template>.json the photo is scanned against) and
"label" (the corpus or synthetic label). The reference scans the stored JPEG decoded like the CLI reads a
photo (color, EXIF orientation applied, then BGR2GRAY in scan), exactly what the phone engine gets.
"""

from __future__ import annotations

import io
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from bubblelibre.layout import layout_sheet
from bubblelibre.render import render
from bubblelibre.scan import ScanError, scan
from bubblelibre.synth import draw_mark, fill, photograph
from bubblelibre.template import from_dict

ENGINE = Path(__file__).resolve().parent.parent
OUT = ENGINE.parent / "app" / "test" / "fixtures" / "photos"
SMOKE = "real-s02-lamp-f010"  # Task 1's smoke test photo: already committed, never rewritten
EXIF = "s03-myphone-window-f045"  # stored as a phone saves it: color, rotated, EXIF orientation 6
SYNTH_SEED = 2000
SYNTH_DPI = 300
# shortcut: small synthetic photos and lower JPEG quality keep the fixtures under 6 MB (desk noise
# does not compress); the reference scans the stored file, so parity is unaffected.
SYNTH_SIZE, SYNTH_QUALITY = (960, 1280), 70
BIG_SIZE, BIG_QUALITY = (4000, 3000), 50
MAX_BYTES = 6 * 1024 * 1024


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


def main() -> None:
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
    total = sum(f.stat().st_size for f in OUT.iterdir())
    print(f"{total / 1e6:.2f} MB in {OUT}")
    if total > MAX_BYTES:
        raise SystemExit("photo fixtures are over 6 MB")


if __name__ == "__main__":
    main()
