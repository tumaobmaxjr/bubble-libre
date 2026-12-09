"""Write the auto-capture gate fixtures: app/test/fixtures/gate/<video>.json + a few <video>-fNNN.png.

Run from engine/: .venv/bin/python tools/export_gate_fixtures.py FRAMES_DIR [LABELS_DIR]
FRAMES_DIR holds real video frames taken every 0.5 s (`bubblelibre frames corpus/*.mp4 <dir>`; not in
git), named sNN-<phone>-<light>-fNNN.jpg; LABELS_DIR/sNN.json are their labels and template.json the
corpus kit sheet (default: FRAMES_DIR's parent).

Each frame is downscaled to 360x640 grayscale, uncompressed like a camera preview frame. <video>.json maps
frame name to what the gate sees on that downscale (Python detect_markers, Laplacian variance, size) and
the reference engine's outcome on the full frame: "read_ok", "refused" (ScanError) or "silent_error"
(read with a wrong unflagged response). The PNG frames (lossless) hold the phone's analyzeFrame to Python.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import cv2

from bubblelibre.evaluate import Report, evaluate_one
from bubblelibre.scan import ScanError, detect_markers, scan
from bubblelibre.template import from_dict

ENGINE = Path(__file__).resolve().parent.parent
OUT = ENGINE.parent / "app" / "test" / "fixtures" / "gate"
# s04-myphone-shadow is the hard one: squares come and go; the gate must never fire on a bad frame there
VIDEOS = ["s01-myphone-window", "s03-myphone-lamp", "s04-myphone-window", "s04-myphone-shadow"]
# analyzeFrame parity: sharp with 4 markers, blurred with 4 (just under the gate's 150), 2 markers,
# none, and a misread marker id (668)
PNG = ["s04-myphone-window-f021", "s03-myphone-lamp-f003", "s04-myphone-shadow-f024",
       "s04-myphone-shadow-f045", "s01-myphone-window-f009", "s04-myphone-shadow-f016",
       "s04-myphone-shadow-f039"]
PREVIEW = (360, 640)  # (width, height): a portrait camera preview frame
MAX_BYTES = 3 * 1024 * 1024


def outcome(gray, template, label: dict) -> str:
    try:
        result = scan(gray, template)
    except ScanError:
        return "refused"
    report = Report()
    evaluate_one(report, "", result, label)
    return "silent_error" if report.silent_errors else "read_ok"


def main() -> None:
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    frames = Path(sys.argv[1])
    labels = Path(sys.argv[2]) if len(sys.argv) == 3 else frames.parent
    template = from_dict(json.loads((labels / "template.json").read_text()))
    OUT.mkdir(parents=True, exist_ok=True)
    for f in OUT.iterdir():
        f.unlink()
    for video in VIDEOS:
        label = json.loads((labels / f"{video.split('-')[0]}.json").read_text())
        doc = {}
        for f in sorted(frames.glob(f"{video}-f*.jpg")):
            gray = cv2.imread(str(f), cv2.IMREAD_GRAYSCALE)
            small = cv2.resize(gray, PREVIEW, interpolation=cv2.INTER_AREA)
            doc[f.stem.rsplit("-", 1)[1]] = {
                "markers": [[mid, c.tolist()] for mid, c in detect_markers(small)],
                "sharpness": cv2.Laplacian(small, cv2.CV_64F).var(),
                "size": list(PREVIEW),
                "outcome": outcome(gray, template, label),
            }
            if f.stem in PNG:
                cv2.imwrite(str(OUT / f"{f.stem}.png"), small)
        if not doc:
            raise SystemExit(f"no frames of {video} in {frames}")
        (OUT / f"{video}.json").write_text(json.dumps(doc) + "\n")
        counts = {k: [d["outcome"] for d in doc.values()].count(k) for k in ("read_ok", "refused", "silent_error")}
        print(f"{video}: {len(doc)} frames {counts}")
    if len(list(OUT.glob("*.png"))) != len(PNG):
        raise SystemExit("a PNG parity frame is missing")
    total = sum(f.stat().st_size for f in OUT.iterdir())
    print(f"{total / 1e6:.2f} MB in {OUT}")
    if total > MAX_BYTES:
        raise SystemExit("gate fixtures are over 3 MB")


if __name__ == "__main__":
    main()
