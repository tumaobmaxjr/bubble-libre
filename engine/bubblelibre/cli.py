"""Command line: bubblelibre {render,scan,synth,eval}."""

from __future__ import annotations

import argparse
import csv
import json
import sys
from pathlib import Path

import cv2
import numpy as np

from . import grade as grading
from . import render as rendering
from . import synth
from .evaluate import evaluate_dir
from .scan import ScanError, UncutSheet, debug_overlay, scan
from .template import load


def cmd_render(a) -> int:
    t = load(a.template)
    if a.page and t.per_page == 1:
        print("--page needs a multi-up (per_page 2 or 4) template", file=sys.stderr)
        return 1
    rendering.save((rendering.render_page if a.page else rendering.render)(t, a.dpi), a.out, a.dpi)
    print(f"wrote {a.out} ({len(t.questions)} questions, {len(t.all_centers())} bubbles)")
    return 0


def make_key(a, t) -> int:
    img = cv2.imread(a.photos[0])
    if img is None:
        print(f"{a.photos[0]}: cannot read image", file=sys.stderr)
        return 1
    try:
        key, to_fix = grading.key_from_scan(scan(img, t), t)
    except ScanError as e:
        print(f"{a.photos[0]}: {e}", file=sys.stderr)
        return 1
    Path(a.make_key).write_text(json.dumps(key, indent=1))
    print(f"wrote {a.make_key} ({len(key['questions'])} questions)")
    if to_fix:
        print("fix these questions on the key: " + ", ".join(to_fix))
    return 1 if to_fix else 0


def cmd_scan(a) -> int:
    t = load(a.template)
    key = grading.load_key(a.key) if a.key else None
    if a.make_key:
        return make_key(a, t)
    rows, failed = [], 0
    for photo in a.photos:
        img = cv2.imread(photo)
        if img is None:
            print(f"{photo}: cannot read image", file=sys.stderr)
            failed += 1
            continue
        try:
            res = scan(img, t, keep_aligned=bool(a.debug))
        except ScanError as e:
            print(f"{photo}: {e}" + (": show one sheet at a time" if isinstance(e, UncutSheet) else ""),
                  file=sys.stderr)
            failed += 1
            continue
        out = {"photo": photo, **res.to_dict()}
        if key:
            g = grading.grade(res.responses, key, res.flagged())
            out["score"], out["max_score"], out["needs_review"] = g.score, g.max_score, g.needs_review
            out["status"] = g.status
        print(json.dumps(out))
        rows.append(out)
        if a.debug:
            Path(a.debug).mkdir(parents=True, exist_ok=True)
            cv2.imwrite(str(Path(a.debug) / (Path(photo).stem + "-debug.png")), debug_overlay(res, t))
    if a.csv and rows:
        qids = [q.id for q in t.questions]
        with open(a.csv, "w", newline="") as f:
            w = csv.writer(f)
            extra = ["score", "max_score", "status"] if key else []
            w.writerow(["photo", *extra, "flags", *qids])
            for r in rows:
                fmt = lambda v: "" if v is None else ("|".join(map(str, v)) if isinstance(v, list) else v)  # noqa: E731
                flags = ";".join(f"{fl['question']}:{fl['reason']}" for fl in r["flags"])
                w.writerow([r["photo"], *[fmt(r[k]) for k in extra], flags, *[fmt(r["responses"].get(q)) for q in qids]])
    return 1 if failed else 0


SYNTH_DPI = 300  # resolution the synthetic sheets are rendered at


def cmd_synth(a) -> int:
    t = load(a.template)
    out = Path(a.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    for i in range(a.count):
        rng = np.random.default_rng(a.seed + i)
        ink = str(rng.choice(["pen", "pencil"])) if a.ink == "mixed" else a.ink
        filled = synth.fill(t, rng, dpi=SYNTH_DPI, ink=ink, hard=a.hard)
        dist = synth.sample_distortion(rng, a.realism)
        photo = synth.photograph(filled.image, rng, realism=a.realism, distortion=dist, dpi=SYNTH_DPI)
        name = f"synth-{a.seed + i:04d}"
        cv2.imwrite(str(out / f"{name}.jpg"), photo)
        (out / f"{name}.json").write_text(json.dumps(
            {"responses": filled.labels, "expect_flags": sorted(filled.expect_flags),
             "ink": ink, "realism": a.realism, "distortion": dist.to_dict()}, indent=1))
    print(f"wrote {a.count} photos to {out}")
    return 0


def cmd_kit(a) -> int:
    from .kit import write_kit
    try:
        write_kit(a.spec, a.out_dir, a.count, a.seed, a.uncut, a.glare)
    except ValueError as e:
        print(f"kit: {e}", file=sys.stderr)
        return 1
    print(f"wrote kit for {a.count} sheets to {a.out_dir}: read KIT.md and how-to.pdf, then print the other PDFs")
    return 0


def cmd_frames(a) -> int:
    from .kit import extract_frames
    for video in a.videos:
        try:
            n = extract_frames(video, a.out_dir, a.every)
        except ValueError as e:
            print(e, file=sys.stderr)
            return 1
        print(f"{video}: {n} photos")
    return 0


def cmd_eval(a) -> int:
    templates = {t.id: t for t in map(load, a.templates)}
    if not Path(a.corpus).is_dir():
        print(f"{a.corpus}: no such folder, so no labelled photos found", file=sys.stderr)
        return 1
    report = evaluate_dir(a.corpus, templates).to_dict()
    print(json.dumps(report, indent=2))
    groups = [report, *(report[g] for g in ("glare", "uncut") if g in report)]
    photos = sum(g["photos"] for g in groups)
    if not photos:
        print(f"{a.corpus}: no labelled photos found", file=sys.stderr)
    if report["unlabelled"]:
        print(f"{a.corpus}: {len(report['unlabelled'])} photos have no label file (first: {report['unlabelled'][0]}); "
              "name photos sNN-... or add <photo>.json", file=sys.stderr)
    bad = (not photos or report["unlabelled"] or report["unreadable"]
           or any(g["silent_errors"] or g["uncut_read"] for g in groups))
    return 1 if bad else 0


def cmd_layout(a) -> int:
    from .layout import layout_sheet
    from .template import TemplateError
    try:
        with open(a.spec) as f:
            doc = layout_sheet(json.load(f))
    except (TemplateError, json.JSONDecodeError) as e:  # LayoutError is a TemplateError
        print(f"{a.spec}: {e}", file=sys.stderr)
        return 1
    Path(a.out).write_text(json.dumps(doc, indent=1, ensure_ascii=False))
    print(f"wrote {a.out}")
    return 0


def main(argv=None) -> int:
    p = argparse.ArgumentParser(prog="bubblelibre", description="BubbleLibre reference engine")
    sub = p.add_subparsers(dest="cmd", required=True)

    r = sub.add_parser("render", help="render a template to a printable sheet (.pdf or .png)")
    r.add_argument("template")
    r.add_argument("out")
    r.add_argument("--dpi", type=int, default=300)
    r.add_argument("--page", action="store_true", help="write the A4 page with every copy and the cut lines")
    r.set_defaults(fn=cmd_render)

    s = sub.add_parser("scan", help="read photos of filled sheets")
    s.add_argument("template")
    s.add_argument("photos", nargs="+")
    s.add_argument("--key", help="answer key JSON, to score each sheet")
    s.add_argument("--make-key", metavar="OUT.json", help="write an answer key from the first photo (a filled key sheet)")
    s.add_argument("--csv", help="also write all results to this CSV file")
    s.add_argument("--debug", metavar="DIR", help="write an overlay image per photo to DIR")
    s.set_defaults(fn=cmd_scan)

    y = sub.add_parser("synth", help="generate synthetic filled-sheet photos with labels")
    y.add_argument("template")
    y.add_argument("out_dir")
    y.add_argument("--count", type=int, default=10)
    y.add_argument("--seed", type=int, default=0)
    y.add_argument("--ink", choices=["pencil", "pen", "mixed"], default="pencil",
                   help="mixed picks pen or pencil for each photo")
    y.add_argument("--hard", action="store_true", help="add faint, double and erased marks")
    y.add_argument("--realism", choices=["basic", "hard"], default="basic",
                   help="basic: planar perspective only; hard: also page curl, lens distortion, "
                        "a far phone (sheet ~1200 px tall) and glare")
    y.set_defaults(fn=cmd_synth)

    k = sub.add_parser("kit", help="printable sheet, fill instructions and labels for real photos")
    k.add_argument("spec", help="quiz spec JSON, e.g. sheets/50-abcd.json")
    k.add_argument("out_dir")
    k.add_argument("--count", type=int, default=5)
    k.add_argument("--seed", type=int, default=1)
    k.add_argument("--uncut", type=int, default=0, help="uncut A4 pages to print (multi-up specs; the half kit uses 3)")
    k.add_argument("--glare", type=int, default=0,
                   help="glare sheets per paper size (half and full page; multi-up specs; the half kit uses 3)")
    k.set_defaults(fn=cmd_kit)

    f = sub.add_parser("frames", help="turn kit videos (sNN-<phone>-<light>.mp4) into labelled photos")
    f.add_argument("videos", nargs="+")
    f.add_argument("out_dir")
    f.add_argument("--every", type=float, default=0.5, help="seconds between saved frames")
    f.set_defaults(fn=cmd_frames)

    e = sub.add_parser("eval", help="measure accuracy over a labelled corpus directory")
    e.add_argument("corpus")
    e.add_argument("templates", nargs="+")
    e.set_defaults(fn=cmd_eval)

    lo = sub.add_parser("layout", help="lay out a quiz spec (sections) as a template")
    lo.add_argument("spec")
    lo.add_argument("out")
    lo.set_defaults(fn=cmd_layout)

    a = p.parse_args(argv)
    return a.fn(a)


if __name__ == "__main__":
    sys.exit(main())
