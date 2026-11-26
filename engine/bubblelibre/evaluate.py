"""Accuracy harness over a corpus (ADR-0007).

A corpus directory holds photos (`*.jpg`, `*.png`) and a label file per photo, found as `<photo>.json`,
then `<sNN>.json` (the part of the name before the first "-") next to it, then one folder up (frames
live in `frames/`, labels beside it):

    {"responses": {"q1": "B", "q2": null, ...}, "expect_flags": ["q7"]}

A label with `"copies": [label, label]` (an uncut page: the filled top copy and the blank bottom one)
counts a photo as correct when it matches either copy. A label with `"light"` ("shine", "window",
"yellow") puts the photo in the glare group, reported apart under `glare`. `copies` frames (uncut pages) are
likewise reported apart under `uncut`, so they never count in the half-sheet marker-fit share.

Metrics:
- read rate:         photos the engine could read at all
- question accuracy: questions whose response matches the label, or that are flagged when the
                     label expects a flag
- flag rate:         flagged questions / all questions
- silent errors:     wrong responses that were NOT flagged (target: 0)
- refusals:          unreadable photos by reason ("uncut": repeated markers, "marker_fit": markers fit no one copy)
- uncut read:        photos read although their markers repeat an id (must be 0)
- marker fit:        median / p95 / p99 / max of the marker-corner residual (mm) over multi-up frames that got
                     as far as alignment. Frames over MAX_MARKER_FIT_MM are refused as `marker_fit`; they
                     are also graded in `marker_fit_shadow` (would they have been silent errors?) and
                     counted in `marker_fit_refused_share` (the gate: at most 2% of otherwise-readable frames).
"""

from __future__ import annotations

import json
import math
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Mapping

import cv2
import numpy as np

from .scan import MAX_MARKER_FIT_MM, MarkerFit, ScanError, UncutSheet, _to_gray, detect_markers, scan
from .template import Template

PHOTO_SUFFIXES = {".jpg", ".jpeg", ".png"}


@dataclass
class Report:
    photos: int = 0
    unreadable: list[str] = field(default_factory=list)
    questions: int = 0
    correct: int = 0
    flagged: int = 0
    silent_errors: list[tuple[str, str, object, object]] = field(default_factory=list)  # photo, qid, got, want
    missed_flags: list[tuple[str, str]] = field(default_factory=list)  # expected a flag, got a confident answer
    refusals: dict[str, int] = field(default_factory=dict)  # reason -> unreadable photos
    max_marker_fit_mm: float | None = None  # over read multi-up photos
    unlabelled: list[str] = field(default_factory=list)  # photos with no label file (not counted in `photos`)
    uncut_read: int = 0  # read although the markers repeat an id: must stay 0
    fits: list[float] = field(default_factory=list)  # marker fit of every multi-up frame that was aligned
    marker_fit_otherwise_readable: int = 0  # refused only for marker fit
    shadow: "Report | None" = None  # those frames, graded as if they had been read
    glare: "Report | None" = None  # photos whose label has a "light"
    uncut: "Report | None" = None  # photos whose label has "copies"

    def to_dict(self) -> dict:
        q = max(self.questions, 1)
        read = self.photos - len(self.unreadable)
        fits = np.array(self.fits)
        out = {
            "photos": self.photos,
            "read_rate": round((self.photos - len(self.unreadable)) / max(self.photos, 1), 4),
            "questions": self.questions,
            "question_accuracy": round(self.correct / q, 4),
            "flag_rate": round(self.flagged / q, 4),
            "silent_errors": len(self.silent_errors),
            "silent_error_rate": round(len(self.silent_errors) / q, 5),
            "missed_flags": len(self.missed_flags),
            "unreadable": self.unreadable,
            "refusals": self.refusals,
            "max_marker_fit_mm": None if self.max_marker_fit_mm is None else round(self.max_marker_fit_mm, 3),
            "unlabelled": self.unlabelled,
            "uncut_read": self.uncut_read,
            "marker_fit_mm": None if not self.fits else {
                "median": round(float(np.median(fits)), 3), "p95": round(float(np.percentile(fits, 95)), 3),
                "p99": round(float(np.percentile(fits, 99)), 3), "max": round(float(fits.max()), 3)},
            "marker_fit_otherwise_readable": self.marker_fit_otherwise_readable,
            "marker_fit_refused_share": round(self.marker_fit_otherwise_readable
                                              / max(read + self.marker_fit_otherwise_readable, 1), 4),
            "silent_error_details": [
                {"photo": p, "question": qid, "got": got, "want": want} for p, qid, got, want in self.silent_errors
            ],
        }
        if self.shadow:
            out["marker_fit_shadow"] = {k: v for k, v in self.shadow.to_dict().items()
                                        if k in ("photos", "questions", "silent_errors", "silent_error_details")}
        if self.glare:
            out["glare"] = self.glare.to_dict()
        if self.uncut:
            out["uncut"] = self.uncut.to_dict()
        return out


def evaluate_one(report: Report, name: str, result, label: dict) -> None:
    if "copies" in label:  # an uncut page: right when the photo matches either copy
        trials = []
        for copy in label["copies"]:
            trial = Report()
            evaluate_one(trial, name, result, copy)
            trials.append(trial)
        best = min(trials, key=lambda r: len(r.silent_errors))
        for f in ("questions", "correct", "flagged"):
            setattr(report, f, getattr(report, f) + getattr(best, f))
        report.silent_errors += best.silent_errors
        report.missed_flags += best.missed_flags
        return
    flagged = result.flagged()
    expect = set(label.get("expect_flags", []))
    for qid, want in label["responses"].items():
        got = result.responses.get(qid)
        report.questions += 1
        if qid in flagged:
            report.flagged += 1
            # A flag is never a wrong grade: the teacher confirms it. Needless flags show up in flag_rate.
            report.correct += 1
        elif qid in expect:
            report.missed_flags.append((name, qid))
            if got == want:
                report.correct += 1
            else:
                report.silent_errors.append((name, qid, got, want))
        elif got == want:
            report.correct += 1
        else:
            report.silent_errors.append((name, qid, got, want))


def _label_path(photo: Path) -> Path | None:
    """photo.json, else sNN.json beside it (s07-pixel7-lamp-f001.jpg -> s07.json), else one folder up."""
    prefix = photo.stem.split("-")[0] + ".json"
    return next((p for p in (photo.with_suffix(".json"), photo.parent / prefix, photo.parent.parent / prefix)
                 if p.exists()), None)


def _evaluate_photo(report: Report, photo: Path, label: dict, templates: Mapping[int, Template]) -> None:
    report.photos += 1
    img = cv2.imread(str(photo))
    try:  # no fit bound here: a frame over it is refused below, so it can also be graded as if read
        result = scan(img, templates, max_marker_fit_mm=math.inf)
    except ScanError as e:
        try:  # the reason production gives: a frame with a bad fit that fails another check first is a marker_fit refusal
            scan(img, templates)
        except ScanError as prod:
            e = prod
        report.unreadable.append(photo.name)
        reason = ("uncut" if isinstance(e, UncutSheet) else "marker_fit" if isinstance(e, MarkerFit)
                  else str(e).split(":")[0].split(";")[0])
        report.refusals[reason] = report.refusals.get(reason, 0) + 1
        return
    fit = result.marker_fit_mm
    if fit is not None:
        report.fits.append(fit)
        if fit > MAX_MARKER_FIT_MM:
            report.unreadable.append(photo.name)
            report.refusals["marker_fit"] = report.refusals.get("marker_fit", 0) + 1
            report.marker_fit_otherwise_readable += 1
            report.shadow = report.shadow or Report()
            report.shadow.photos += 1
            evaluate_one(report.shadow, photo.name, result, label)
            return
        report.max_marker_fit_mm = max(report.max_marker_fit_mm or 0.0, fit)
        ids = [m for m, _ in detect_markers(_to_gray(img))]
        report.uncut_read += len(ids) != len(set(ids))
    evaluate_one(report, photo.name, result, label)


def evaluate_dir(corpus: str | Path, templates: Mapping[int, Template]) -> Report:
    report = Report()
    for photo in sorted(Path(corpus).iterdir()):
        if photo.suffix.lower() not in PHOTO_SUFFIXES:
            continue
        label_path = _label_path(photo)
        if label_path is None:
            report.unlabelled.append(photo.name)
            continue
        label = json.loads(label_path.read_text())
        target = report
        if "light" in label:
            target = report.glare = report.glare or Report()
        elif "copies" in label:
            target = report.uncut = report.uncut or Report()
        _evaluate_photo(target, photo, label, templates)
    return report
