"""Synthetic --realism hard eval at the sizes a phone camera gives (camera-live spec, engine validation step 2).

A portrait 16:9 (or --four-three) photo `--photo-width` pixels wide with the sheet width/1.08 of it (less when tilted): 2160 is a 4K
photo, 1080 is 1080p, 720 is the old camera; 3000 and 6120 with
--four-three are 12 and 50 MP. The 3,000 photos of ADR-0005 (half sheet seeds 1 and 2, format 1 50q
seed 1 and 20q seed 2), read in memory: nothing is written.

    PYTHONPATH=engine python engine/tools/size_eval.py --photo-width 2160

Iterate with the default (--n 50); run --full (n 750, the release gate) once before merging an engine change.
Results are cached in engine/.eval-cache/ by engine code, sheets and args; --no-cache forces a run.
"""

from __future__ import annotations

import argparse
import dataclasses
import hashlib
import json
import sys
from multiprocessing import Pool
from pathlib import Path

import cv2
import numpy as np

from bubblelibre.evaluate import Report, evaluate_one
from bubblelibre.layout import layout_sheet
from bubblelibre.scan import ScanError, scan
from bubblelibre.synth import fill, photograph, sample_distortion
from bubblelibre.template import from_dict

ENGINE = Path(__file__).resolve().parent.parent
SHEETS = ENGINE / "sheets"
SETS = (("half", 1), ("half", 2), ("50q", 1), ("20q", 2))
DPI = 300  # the sheet is rendered wider than any photo shows it
FULL_N = 750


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


def run(width: int, n: int = FULL_N, jobs: int = 4, aspect: float = 16 / 9) -> dict:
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


def cached(args: dict, compute, root: Path = ENGINE, use: bool = True) -> str:
    """The saved output for this engine code and these args, else compute() and save it."""
    h = hashlib.sha256(json.dumps(args, sort_keys=True).encode())
    for f in sorted([*root.glob("bubblelibre/**/*.py"), *root.glob("tools/size_eval.py"), *root.glob("sheets/*.json")]):
        data = f.read_bytes()
        h.update(f"\0{f.relative_to(root)}\0{len(data)}\0".encode() + data)
    path = root / ".eval-cache" / f"{h.hexdigest()}.json"
    if use and path.exists():
        print(f"cached result: {path}", file=sys.stderr)
        return path.read_text()
    out = compute()
    path.parent.mkdir(exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(out)
    tmp.replace(path)  # an interrupted write must not leave a half result behind
    return out


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--photo-width", type=int, required=True)
    size = ap.add_mutually_exclusive_group()
    size.add_argument("--n", type=int, default=50, help="photos per set (4 sets)")
    size.add_argument("--full", dest="n", action="store_const", const=FULL_N, help=f"n {FULL_N}, the release gate")
    ap.add_argument("--no-cache", action="store_true", help="run even if this result is saved")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--four-three", action="store_true", help="a 4:3 photo (the full sensor) instead of 16:9")
    a = ap.parse_args()
    aspect = 4 / 3 if a.four_three else 16 / 9
    mode = "full" if a.n >= FULL_N else "quick"

    def compute() -> str:
        result = {"mode": f"{mode} (n={a.n})", **run(a.photo_width, a.n, a.jobs, aspect)}
        return json.dumps(result, indent=1, default=str)

    args = {"width": a.photo_width, "n": a.n, "aspect": aspect}  # not jobs: it does not change the result
    print(cached(args, compute, use=not a.no_cache))


if __name__ == "__main__":
    main()
