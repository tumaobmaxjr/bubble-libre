"""Letters-in-bubbles A/B, synthetic round (spec "Letters and digits inside bubbles: the A/B test", step 1).

The same half-page quiz is rendered as A (no letters) and as B at two greys; each photo uses the same fill plan and
the same distortions in every variant, so the letters are the only difference.

    .venv/bin/python tools/letters_ab.py --n 300 --seed 1
"""

from __future__ import annotations

import argparse
import json

import numpy as np

from bubblelibre import render as rendering
from bubblelibre.evaluate import Report, evaluate_one
from bubblelibre.layout import layout_sheet
from bubblelibre.scan import ScanError, scan
from bubblelibre.synth import fill, photograph
from bubblelibre.template import from_dict

SPEC = {"id": 11, "name": "A/B", "per_page": 2, "sections": [{"type": "options", "options": 4, "count": 20}]}
DPI = 200
PHOTO = (2000, 1500)
VARIANTS = {"A": None, "B0.35": 0.35, "B0.55": 0.55}  # letter darkness; None = no letters


def _empty_cells(t, sheet: np.ndarray, blank: np.ndarray) -> dict[str, np.ndarray]:
    """Bubbles the fill plan left untouched (no mark pixel inside the bubble)."""
    r = t.bubble_d_mm / 2 * DPI / 25.4
    out = {}
    for q in t.questions:
        empty = np.zeros(q.shape, bool)
        for i in range(q.shape[0]):
            for j in range(q.shape[1]):
                cx, cy = q.centers[i, j] * DPI / 25.4
                win = (slice(int(cy - r), int(cy + r) + 1), slice(int(cx - r), int(cx + r) + 1))
                empty[i, j] = (sheet[win] == blank[win]).all()
        out[q.id] = empty
    return out


def _variant(darkness: float | None, n: int, seed: int) -> dict:
    t = from_dict(layout_sheet({**SPEC, "letters": darkness is not None}))
    old = rendering.LETTER_DARKNESS
    rendering.LETTER_DARKNESS = darkness if darkness is not None else old
    try:
        blank = rendering.render(t, DPI)
        report, empties, labels = Report(), [], []
        for k in range(n):
            rng = np.random.default_rng([seed, k])  # same plan and photo in every variant: render draws no numbers
            filled = fill(t, rng, dpi=DPI, hard=True)
            photo = photograph(filled.image, rng, size=PHOTO, realism="hard", dpi=DPI)
            labels.append(filled.labels)
            report.photos += 1
            try:
                res = scan(photo, t)
            except ScanError:
                report.unreadable.append(str(k))
                continue
            evaluate_one(report, str(k), res, {"responses": filled.labels, "expect_flags": filled.expect_flags})
            for qid, empty in _empty_cells(t, filled.image, blank).items():
                empties.extend(res.fill_scores[qid][empty].tolist())
    finally:
        rendering.LETTER_DARKNESS = old
    d = report.to_dict()
    return {"silent_errors": d["silent_errors"], "flag_rate": d["flag_rate"], "read_rate": d["read_rate"],
            "empty_spread": round(float(np.std(empties)), 4), "empty_mean": round(float(np.mean(empties)), 4),
            "silent_error_details": d["silent_error_details"], "labels": labels}


def run(n: int, seed: int) -> dict[str, dict]:
    return {name: _variant(dark, n, seed) for name, dark in VARIANTS.items()}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--n", type=int, default=300)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--out", default="letters_ab.json")
    a = ap.parse_args()
    out = run(a.n, a.seed)
    print(f"{'variant':8} {'silent_errors':>13} {'flag_rate':>9} {'read_rate':>9} {'empty_spread':>12} {'empty_mean':>10}")
    for name, m in out.items():
        print(f"{name:8} {m['silent_errors']:>13} {m['flag_rate']:>9.4f} {m['read_rate']:>9.4f} "
              f"{m['empty_spread']:>12.4f} {m['empty_mean']:>10.4f}")
    with open(a.out, "w") as f:
        json.dump({k: {m: v for m, v in row.items() if m != "labels"} for k, row in out.items()}, f, indent=1)


if __name__ == "__main__":
    main()
