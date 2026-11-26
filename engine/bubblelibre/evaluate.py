"""Accuracy harness over a corpus (ADR-0007).

A corpus directory holds photos (`*.jpg`, `*.png`) and, next to each, a label file with the
same stem and `.json`:

    {"responses": {"q1": "B", "q2": null, ...}, "expect_flags": ["q7"]}

Metrics:
- read rate:         photos the engine could read at all
- question accuracy: questions whose response matches the label, or that are flagged when the
                     label expects a flag
- flag rate:         flagged questions / all questions
- silent errors:     wrong responses that were NOT flagged (target: 0)
- refusals:          unreadable photos by reason ("uncut": repeated markers, "marker_fit": markers fit no one copy)
- max marker fit:    largest marker-corner residual of a read multi-up photo, in mm (recorded; the gate is at most
                     2% of otherwise-readable frames over MAX_MARKER_FIT_MM)
"""

from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Mapping

import cv2

from .scan import MarkerFit, ScanError, UncutSheet, scan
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

    def to_dict(self) -> dict:
        q = max(self.questions, 1)
        return {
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
            "silent_error_details": [
                {"photo": p, "question": qid, "got": got, "want": want} for p, qid, got, want in self.silent_errors
            ],
        }


def evaluate_one(report: Report, name: str, result, label: dict) -> None:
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


def evaluate_dir(corpus: str | Path, templates: Mapping[int, Template]) -> Report:
    report = Report()
    for photo in sorted(Path(corpus).iterdir()):
        if photo.suffix.lower() not in PHOTO_SUFFIXES:
            continue
        label_path = photo.with_suffix(".json")
        if not label_path.exists():  # photos of kit sheets: s07-pixel7-lamp.jpg -> s07.json
            label_path = photo.parent / (photo.stem.split("-")[0] + ".json")
        if not label_path.exists():
            continue
        report.photos += 1
        label = json.loads(label_path.read_text())
        img = cv2.imread(str(photo))
        try:
            result = scan(img, templates)
        except ScanError as e:
            report.unreadable.append(photo.name)
            reason = ("uncut" if isinstance(e, UncutSheet) else "marker_fit" if isinstance(e, MarkerFit)
                      else str(e).split(":")[0].split(";")[0])
            report.refusals[reason] = report.refusals.get(reason, 0) + 1
            continue
        if result.marker_fit_mm is not None:
            report.max_marker_fit_mm = max(report.max_marker_fit_mm or 0.0, result.marker_fit_mm)
        evaluate_one(report, photo.name, result, label)
    return report
