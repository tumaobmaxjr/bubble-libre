"""Write app/test/fixtures/read.json: read-logic cases computed by the Python reference engine.

Run from engine/: .venv/bin/python tools/export_read_fixtures.py
Each case stores its inputs and the output of the same-named function in bubblelibre/scan.py.
"""
import dataclasses
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]

from bubblelibre import load
from bubblelibre.scan import (FAR_SHIFT_MM, PHOTO_REASONS, PX_PER_MM, Flag, compensate_contrast, misaligned,
                              needs_retake, read_question, sheet_thresholds)

TEMPLATE = ROOT / "templates" / "sample-quiz.json"
t = load(TEMPLATE)
rng = np.random.default_rng(0)
REASONS = ["ambiguous", "multiple", "blank", "erased", "invalid_rank", "low_contrast"]


def random_sheet():
    """Fill scores of a whole sheet: mostly empty bubbles, some marks, unimodal or bimodal."""
    n = int(rng.integers(1, 300))
    empty = rng.normal(rng.uniform(0.0, 0.15), 0.03, n)
    marks = rng.normal(rng.uniform(0.3, 0.9), 0.08, n)
    s = np.where(rng.random(n) < rng.uniform(0.0, 0.4), marks, empty)
    return np.clip(s, 0.0, 1.0)


def thresholds_dict(th):
    return dataclasses.asdict(th)


GROUPS = [("single", False), ("single", True), ("multi", False), ("digit_columns", False), ("ranking", False)]


def read_case():
    # pick the read rule first (single twice: one row, and the multi-row matrix), then a question
    kind = GROUPS[int(rng.integers(len(GROUPS)))]
    q = rng.choice([q for q in t.questions if (q.read_rule, q.shape[0] > 1 and q.read_rule == "single") == kind])
    q = dataclasses.replace(q, required=bool(rng.random() < 0.5))
    th = sheet_thresholds(random_sheet())
    rows, cols = q.shape
    # about a third of the scores near each threshold (ghost, low, high), sometimes exactly on it
    near = np.array([th.ghost, th.low, th.high])[rng.integers(3, size=(rows, cols))]
    scores = near + rng.normal(0.0, 0.03, (rows, cols)) * (rng.random((rows, cols)) > 0.15)
    if rng.random() < 0.5:
        # a clean sheet: one mark per row (per column for digits), the rest empty, a few cells perturbed
        clean = np.full((rows, cols), th.empty)
        if q.read_rule == "digit_columns":
            clean[rng.integers(rows, size=cols), np.arange(cols)] = th.filled
        elif q.read_rule == "ranking":
            # a valid order, or a repeated position / unmarked item (invalid_rank)
            ranks = rng.permutation(cols)[:rows] if rng.random() < 0.6 else rng.integers(cols, size=rows)
            clean[np.arange(rows), ranks] = th.filled
            if rng.random() < 0.3:
                clean[rng.integers(rows)] = th.empty
        else:
            clean[np.arange(rows), rng.integers(cols, size=rows)] = th.filled
        if q.read_rule == "digit_columns" and rng.random() < 0.4:
            clean[:, rng.integers(cols)] = th.empty  # a leading, trailing or inner gap
        perturb = rng.integers(0, 3)
        idx = rng.integers(rows, size=perturb), rng.integers(cols, size=perturb)
        clean[idx] = scores[idx]
        scores = clean
        if q.read_rule == "multi" and rng.random() < 0.5:
            scores[0, rng.integers(cols)] = th.filled
        if rng.random() < 0.2:
            scores[:] = th.empty
    value, flags = read_question(q, scores, th)
    return {"question": q.id, "required": q.required, "scores": scores.tolist(),
            "thresholds": thresholds_dict(th), "value": value, "flags": [f.to_dict() for f in flags]}


def thresholds_case(i):
    s = rng.uniform(0, 1, i + 1) if i < 3 else random_sheet()
    return {"scores": s.tolist(), "expected": thresholds_dict(sheet_thresholds(s))}


def retake_case():
    n_q = int(rng.integers(1, 40))
    flags = [Flag(f"q{rng.integers(n_q)}", str(rng.choice(REASONS)), []) for _ in range(rng.integers(0, 3 * n_q))]
    return {"flags": [f.to_dict() for f in flags], "n_questions": n_q, "expected": needs_retake(flags, n_q)}


def misaligned_case():
    far = FAR_SHIFT_MM * PX_PER_MM
    n = int(rng.integers(0, 30))
    pool = [0.0, 1.0, -3.0, far - 1, far, -far, far + 1, 24.0]
    shifts = {f"q{i}": (float(rng.choice(pool)) if rng.random() < 0.3 else float(rng.integers(-8, 9)),
                        float(rng.choice(pool)) if rng.random() < 0.1 else float(rng.integers(-8, 9)))
              for i in range(n)}
    return {"shifts": {k: list(v) for k, v in shifts.items()}, "expected": misaligned(shifts)}


def contrast_case():
    scores = {q.id: rng.uniform(0, 1, q.shape) for q in t.questions[: int(rng.integers(1, 6))]}
    pool = [0.0, 1e-7, 0.3, 0.4, 1.0, 1.7]
    contrast = {qid: float(rng.choice(pool)) if rng.random() < 0.4 else float(rng.uniform(0, 2)) for qid in scores}
    out = compensate_contrast(scores, contrast)
    return {"scores": {k: v.tolist() for k, v in scores.items()}, "contrast": contrast,
            "expected": {k: v.tolist() for k, v in out.items()}}


out = {
    "template": json.loads(TEMPLATE.read_text()),
    "read_question": [read_case() for _ in range(300)],
    "sheet_thresholds": [thresholds_case(i) for i in range(50)],
    "needs_retake": [retake_case() for _ in range(30)],
    "misaligned": [misaligned_case() for _ in range(30)],
    "compensate_contrast": [contrast_case() for _ in range(30)],
}
# every read rule and every flag reason the read rules produce must be exercised
rules = {t.question(c["question"]).read_rule for c in out["read_question"]}
reasons = {f["reason"] for c in out["read_question"] for f in c["flags"]}
assert rules == {"single", "multi", "digit_columns", "ranking"}, rules
assert reasons == {"ambiguous", "multiple", "blank", "erased", "invalid_rank"}, reasons
assert {c["expected"] for c in out["needs_retake"]} == {True, False}
assert {c["expected"] for c in out["misaligned"]} == {True, False}
assert set(PHOTO_REASONS) <= set(REASONS)
dest = ROOT.parent / "app" / "test" / "fixtures" / "read.json"
dest.write_text(json.dumps(out, indent=1))
print("wrote", dest, {k: len(v) for k, v in out.items() if isinstance(v, list)})
