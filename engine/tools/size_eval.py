"""Synthetic --realism hard eval at the sizes a phone camera gives (camera-live spec, engine validation step 2).

A portrait 16:9 (or --four-three) photo `--photo-width` pixels wide with the sheet width/1.08 of it (less when tilted): 2160 is a 4K
photo, 1080 is 1080p, 720 is the old camera; 3000 and 6120 with
--four-three are 12 and 50 MP. The 3,000 photos of ADR-0005 (half sheet seeds 1 and 2, format 1 50q
seed 1 and 20q seed 2), read in memory: nothing is written.

    PYTHONPATH=engine python engine/tools/size_eval.py --photo-width 2160
"""

from __future__ import annotations

import argparse
import dataclasses
import json
from multiprocessing import Pool
from pathlib import Path

import cv2
import numpy as np

from bubblelibre.evaluate import Report, evaluate_one
from bubblelibre.layout import layout_sheet
from bubblelibre.scan import ScanError, scan
from bubblelibre.synth import fill, photograph, sample_distortion
from bubblelibre.template import from_dict

SHEETS = Path(__file__).resolve().parent.parent / "sheets"
SETS = (("half", 1), ("half", 2), ("50q", 1), ("20q", 2))
DPI = 300  # the sheet is rendered wider than any photo shows it


def templates() -> dict:
    names = {"half": "half-20-abcd", "50q": "50-abcd", "20q": "20-abcd"}
    return {k: from_dict(layout_sheet(json.loads((SHEETS / f"{v}.json").read_text()))) for k, v in names.items()}


def photo_of(t, seed: int, k: int, width: int, aspect: float = 16 / 9):
    rng = np.random.default_rng([seed, k])
    filled = fill(t, rng, dpi=DPI, hard=True)
    h, w = filled.image.shape
    dist = dataclasses.replace(sample_distortion(rng), sheet_px=round(width / 1.08 * h / w))
    return filled, photograph(filled.image, rng, size=(width, round(width * aspect)), realism="hard",
                              distortion=dist, dpi=DPI)


def _one(job) -> Report:
    name, seed, k, width, aspect = job
    t = templates()[name]
    filled, photo = photo_of(t, seed, k, width, aspect)
    report, tag = Report(photos=1), f"{name}-{seed}-{k}"
    try:
        evaluate_one(report, tag, scan(photo, t), {"responses": filled.labels, "expect_flags": filled.expect_flags})
    except ScanError:
        report.unreadable.append(tag)
    return report


def run(width: int, n: int = 750, jobs: int = 4, aspect: float = 16 / 9) -> dict:
    work = [(name, seed, k, width, aspect) for name, seed in SETS for k in range(n)]
    if jobs == 1:
        reports = list(map(_one, work))
    else:
        cv2.setNumThreads(1)
        with Pool(jobs, initializer=cv2.setNumThreads, initargs=(1,)) as pool:
            reports = pool.map(_one, work, chunksize=4)
    out = {}
    for group in ("all", "half", "50q", "20q"):
        picked = [r for job, r in zip(work, reports) if group in ("all", job[0])]
        total = Report()
        for f in ("photos", "questions", "correct", "flagged"):
            setattr(total, f, sum(getattr(r, f) for r in picked))
        for f in ("unreadable", "silent_errors", "missed_flags"):
            setattr(total, f, [x for r in picked for x in getattr(r, f)])
        d = total.to_dict()
        out[group] = {k: d[k] for k in ("photos", "read_rate", "flag_rate", "silent_errors", "silent_error_details")}
    return {**out.pop("all"), "sets": out}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--photo-width", type=int, required=True)
    ap.add_argument("--n", type=int, default=750, help="photos per set (4 sets)")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--four-three", action="store_true", help="a 4:3 photo (the full sensor) instead of 16:9")
    a = ap.parse_args()
    print(json.dumps(run(a.photo_width, a.n, a.jobs, 4 / 3 if a.four_three else 16 / 9), indent=1, default=str))


if __name__ == "__main__":
    main()
