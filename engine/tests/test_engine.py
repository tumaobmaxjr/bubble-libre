from pathlib import Path

import numpy as np
import pytest

from bubblelibre import ScanError, TemplateError, load, scan
from bubblelibre.grade import grade, score_question
from bubblelibre.render import render
from bubblelibre.synth import draw_mark, fill, photograph
from bubblelibre.template import from_dict

TEMPLATES = Path(__file__).parent.parent / "templates"
DPI = 200
PHOTO = (2000, 2700)


@pytest.fixture(scope="module")
def t():
    return load(TEMPLATES / "sample-quiz.json")


def marked(t, marks, ink="pencil", seed=0):
    """Render the sheet with explicit marks: {(qid, row, col): kind}."""
    rng = np.random.default_rng(seed)
    img = render(t, DPI)
    for (qid, r, c), kind in marks.items():
        draw_mark(img, t.question(qid).centers[r, c], t, DPI, kind, rng)
    return img


def shoot(img, seed=0, **kw):
    return photograph(img, np.random.default_rng(seed), size=PHOTO, **kw)


def flags_by_q(res):
    return {f.question_id: f for f in res.flags}


# --- templates --------------------------------------------------------------------------

def test_sample_template_expands_all_answer_types(t):
    types = {q.answer_type for q in t.questions}
    assert types == {"options", "true_false", "multi_select", "ordinal_scale", "numerical", "code", "matrix", "ranking"}
    assert t.question("student_id").shape == (10, 6)
    assert t.question("r1").shape == (4, 4)


def base_doc(**block):
    return {"format": 1, "id": 3, "blocks": [{"type": "options", "options": 4, "first": 1, "count": 2, "x_mm": 40, "y_mm": 60, **block}]}


def test_overlapping_blocks_are_rejected():
    doc = base_doc()
    doc["blocks"].append(dict(doc["blocks"][0], first=10, x_mm=42))
    with pytest.raises(TemplateError, match="overlap"):
        from_dict(doc)


def test_bubble_on_a_marker_is_rejected():
    with pytest.raises(TemplateError, match="marker"):
        from_dict(base_doc(x_mm=12, y_mm=12))


@pytest.mark.parametrize("doc,msg", [
    ({"format": 2, "id": 1}, "format"),
    ({"format": 1, "id": 999}, "id"),
    ({"format": 1, "id": 1, "blocks": [{"type": "essay", "x_mm": 50, "y_mm": 50}]}, "unknown block"),
])
def test_bad_templates(doc, msg):
    with pytest.raises(TemplateError, match=msg):
        from_dict(doc)


# --- scanning ---------------------------------------------------------------------------

def test_blank_sheet_reads_blank(t):
    res = scan(shoot(render(t, DPI)), t)
    assert res.responses["q1"] is None
    assert res.responses["q31"] == []
    assert res.responses["m1"] == [None, None, None]
    assert res.responses["r1"] is None
    # only the required Student ID is flagged
    assert [(f.question_id, f.reason) for f in res.flags] == [("student_id", "blank")]


@pytest.mark.parametrize("seed", [1, 2, 3])
def test_random_filled_photos_read_exactly(t, seed):
    rng = np.random.default_rng(seed)
    filled = fill(t, rng, dpi=DPI)
    res = scan(photograph(filled.image, rng, size=PHOTO), t)
    flagged = res.flagged()
    for qid, want in filled.labels.items():
        if qid in flagged:  # only a blank required field may be flagged
            assert qid == "student_id" and want == ""
        else:
            assert res.responses[qid] == want, qid


def test_pen_marks(t):
    rng = np.random.default_rng(7)
    filled = fill(t, rng, dpi=DPI, ink="pen")
    res = scan(photograph(filled.image, rng, size=PHOTO), t)
    assert {q: res.responses[q] for q in filled.labels if q not in res.flagged()} == \
           {q: v for q, v in filled.labels.items() if q not in res.flagged()}


def test_upside_down_photo_and_covered_marker(t):
    img = marked(t, {("q1", 0, 2): "pencil", ("q42", 0, 5): "pencil"})
    res = scan(shoot(img, rotate180=True, cover_corner=True), t)
    assert res.markers_found == 3
    assert res.responses["q1"] == "C"
    assert res.responses["q42"] == "F"


def test_problem_marks_are_flagged(t):
    img = marked(t, {
        ("q1", 0, 0): "pencil", ("q1", 0, 2): "pencil",    # double mark
        ("q2", 0, 1): "faint",                             # faint only
        ("q3", 0, 3): "pencil", ("q3", 0, 0): "erased",    # erased residue next to the answer
        ("q4", 0, 1): "pencil",                            # clean
    })
    res = scan(shoot(img, seed=4), t)
    fl = flags_by_q(res)
    assert fl["q1"].reason == "multiple"
    assert fl["q2"].reason == "ambiguous" and fl["q2"].suggestion == "B"
    assert fl["q3"].reason == "erased" and fl["q3"].suggestion == "D"
    assert "q4" not in fl and res.responses["q4"] == "B"


def test_ranking_with_repeated_position_is_flagged(t):
    img = marked(t, {("r1", 0, 0): "pencil", ("r1", 1, 0): "pencil", ("r1", 2, 2): "pencil", ("r1", 3, 3): "pencil"})
    res = scan(shoot(img, seed=5), t)
    assert flags_by_q(res)["r1"].reason == "invalid_rank"
    assert res.responses["r1"] is None


def test_gap_in_a_code_is_flagged(t):
    marks = {("student_id", d, c): "pencil" for c, d in [(0, 1), (1, 2), (3, 4)]}  # column 2 left blank
    res = scan(shoot(marked(t, marks), seed=6), t)
    f = flags_by_q(res)["student_id"]
    assert f.reason == "ambiguous"
    assert res.responses["student_id"] is None


def test_photo_without_a_sheet_raises(t):
    with pytest.raises(ScanError, match="markers"):
        scan(np.full((1500, 1000, 3), 180, np.uint8), t)


def test_other_template_is_not_read_as_this_one(t):
    other = from_dict(base_doc())
    with pytest.raises(ScanError, match="no known template"):
        scan(shoot(render(other, DPI)), t)


# --- grading ----------------------------------------------------------------------------

@pytest.mark.parametrize("response,key,expected", [
    ("B", {"answer": "B"}, 1.0),
    ("C", {"answer": "B"}, 0.0),
    (None, {"answer": "B"}, 0.0),
    (["A", "C"], {"answer": ["A", "C"], "scoring": "partial"}, 1.0),
    (["A"], {"answer": ["A", "C"], "scoring": "partial"}, 0.5),
    (["A", "B"], {"answer": ["A", "C"], "scoring": "partial"}, 0.0),
    (["C", "A"], {"answer": ["A", "C"]}, 1.0),
    ("124", {"answer": "125", "scoring": "tolerance", "tolerance": 2}, 1.0),
    ("120", {"answer": "125", "scoring": "tolerance", "tolerance": 2}, 0.0),
    (["a", "b", "d", "c"], {"answer": ["a", "b", "c", "d"], "scoring": "per_position"}, 0.5),
    ("3", {"scoring": "record_only"}, 0.0),
])
def test_scoring_rules(response, key, expected):
    assert score_question(response, key) == pytest.approx(expected)


def test_grade_totals_and_review():
    key = {"questions": {"q1": {"answer": "A"}, "q2": {"answer": "B", "points": 2}, "m1": {"scoring": "record_only"}}}
    g = grade({"q1": "A", "q2": "C", "m1": ["1", "2"]}, key, flagged={"q2"})
    assert (g.score, g.max_score) == (1.0, 3.0)
    assert g.needs_review
