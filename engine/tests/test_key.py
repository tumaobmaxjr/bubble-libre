from pathlib import Path

import numpy as np
import pytest

from bubblelibre import load, scan
from bubblelibre.grade import grade, key_from_scan
from bubblelibre.render import render
from bubblelibre.synth import draw_mark, photograph

TEMPLATES = Path(__file__).parent.parent / "templates"
DPI = 200


@pytest.fixture(scope="module")
def t():
    return load(TEMPLATES / "sample-quiz.json")


def photo_of(t, marks):
    rng = np.random.default_rng(0)
    img = render(t, DPI)
    for (qid, r, c) in marks:
        draw_mark(img, t.question(qid).centers[r, c], t, DPI, "pencil", rng)
    return photograph(img, rng, size=(2000, 2700))


def test_key_from_scan_builds_exact_key(t):
    marks = [("q1", 0, 1), ("q31", 0, 0), ("q31", 0, 2)]
    key, to_fix = key_from_scan(scan(photo_of(t, marks), t), t)
    assert key["template_id"] == t.id
    assert key["questions"]["q1"] == {"answer": "B"}
    assert key["questions"]["q31"] == {"answer": ["A", "C"]}
    assert key["questions"]["m1"] == {"scoring": "record_only"}
    assert "student_id" not in key["questions"]
    assert "q1" not in to_fix


def test_key_from_scan_lists_unclear_questions(t):
    marks = [("q1", 0, 1), ("q2", 0, 0), ("q2", 0, 1)]  # q2 double-marked, q3 blank
    key, to_fix = key_from_scan(scan(photo_of(t, marks), t), t)
    assert {"q2", "q3"} <= set(to_fix)
    assert to_fix == sorted(to_fix)
    assert "q3" not in key["questions"]


def test_unchecked_flag_blanks_score():
    key = {"questions": {"q1": {"answer": "A"}, "q2": {"answer": "B"}}}
    g = grade({"q1": "A", "q2": None}, key, flagged={"q2"})
    assert g.score is None and g.status == "needs review" and g.max_score == 2.0


def test_record_only_flag_keeps_score():
    key = {"questions": {"q1": {"answer": "A"}, "m1": {"scoring": "record_only"}}}
    g = grade({"q1": "A", "m1": None}, key, flagged={"m1"})
    assert (g.score, g.status) == (1.0, "ok")


def test_student_id_keeps_leading_zeros(t):
    digits = "004217"
    marks = [("student_id", int(d), i) for i, d in enumerate(digits)]
    assert scan(photo_of(t, marks), t).responses["student_id"] == "004217"


def test_make_key_cli_exits_nonzero_while_questions_need_fixing(tmp_path):
    import cv2
    from bubblelibre.cli import main
    from bubblelibre.render import render
    from bubblelibre.synth import photograph
    template = Path(__file__).parent.parent / "templates" / "sample-quiz.json"
    photo = tmp_path / "blank-key.jpg"  # a blank sheet: every scored question needs fixing
    cv2.imwrite(str(photo), photograph(render(load(template), 200), np.random.default_rng(0), size=(2000, 2700)))
    out = tmp_path / "key.json"
    assert main(["scan", str(template), str(photo), "--make-key", str(out)]) == 1
    assert out.exists()  # still written, with the engine's suggestions, for the teacher to edit
