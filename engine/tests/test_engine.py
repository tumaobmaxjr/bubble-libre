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
    ({"format": 1, "id": 62500}, "id"),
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


def test_upside_down_photo(t):
    img = marked(t, {("q1", 0, 2): "pencil", ("q42", 0, 5): "pencil"})
    res = scan(shoot(img, rotate180=True), t)
    assert res.markers_found == 4
    assert res.responses["q1"] == "C"
    assert res.responses["q42"] == "F"


def test_covered_marker_asks_for_a_retake(t):
    """3 markers leave the far corner's perspective to guesswork: on real 720p video frames that
    misread whole columns without a flag (corpus, 2026-11-03), so all 4 are required."""
    img = marked(t, {("q1", 0, 2): "pencil"})
    with pytest.raises(ScanError, match="all four corner squares"):
        scan(shoot(img, rotate180=True, cover_corner=True), t)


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
    ("042", {"answer": "42"}, 1.0),  # numbers: a sheet's leading zeros do not make it wrong
    ("42", {"answer": "0042"}, 1.0),
    ("043", {"answer": "42"}, 0.0),
])
def test_scoring_rules(response, key, expected):
    assert score_question(response, key) == pytest.approx(expected)


def test_grade_totals_and_review():
    key = {"questions": {"q1": {"answer": "A"}, "q2": {"answer": "B", "points": 2}, "m1": {"scoring": "record_only"}}}
    g = grade({"q1": "A", "q2": "C", "m1": ["1", "2"]}, key, flagged={"q2"})
    assert g.score is None and g.max_score == 3.0
    assert g.needs_review


# --- contrast compensation (glare, overexposure) ----------------------------------------

def test_contrast_compensation_only_boosts():
    from bubblelibre.scan import MAX_BOOST, compensate_contrast
    s = {"a": np.array([[0.1, 0.5]]), "b": np.array([[0.1, 0.5]]), "c": np.array([[0.1, 0.5]])}
    out = compensate_contrast(s, {"a": 1.3, "b": 0.5, "c": 0.05})
    assert out["a"].tolist() == [[0.1, 0.5]]                      # never scaled down
    assert out["b"] == pytest.approx(np.array([[0.2, 1.0]]))
    assert out["c"] == pytest.approx(np.array([[0.1, 0.5]]) * MAX_BOOST)


def washed_out(img, t, qids, keep):
    """Simulate a blown-out glare spot: keep only `keep` of the ink contrast around these questions."""
    ppm = DPI / 25.4
    pts = np.concatenate([t.question(q).centers.reshape(-1, 2) for q in qids]) * ppm
    (x0, y0), (x1, y1) = (pts.min(0) - 6 * ppm).astype(int), (pts.max(0) + 6 * ppm).astype(int)
    region = img[y0:y1, x0:x1].astype(np.float32)
    img[y0:y1, x0:x1] = (255 - (255 - region) * keep).astype(np.uint8)
    return img


@pytest.mark.parametrize("keep", [0.6, 0.4])
def test_faint_mark_under_glare_is_never_a_silent_blank(t, keep):
    img = marked(t, {("q42", 0, 1): "pencil", ("q43", 0, 2): "pencil", ("q44", 0, 3): "faint", ("q45", 0, 4): "pencil"})
    res = scan(shoot(washed_out(img, t, ["q42", "q43", "q44", "q45"], keep=keep), seed=8, shadow=False), t)
    # either read correctly or flagged for the teacher; never a confident blank
    assert res.responses["q44"] == "D" or "q44" in res.flagged()
    assert (res.responses["q42"], res.responses["q43"], res.responses["q45"]) == ("B", "C", "E")


def test_blown_out_area_is_flagged_low_contrast(t):
    img = marked(t, {("q42", 0, 1): "pencil", ("q43", 0, 2): "pencil", ("q1", 0, 0): "pencil"})
    res = scan(shoot(washed_out(img, t, ["q42", "q43"], keep=0.2), seed=9, shadow=False), t)
    fl = flags_by_q(res)
    assert fl["q42"].reason == "low_contrast" and fl["q42"].suggestion in ("B", None)
    assert "q43" in fl
    assert res.responses["q1"] == "A" and "q1" not in fl


def test_retake_rule_counts_only_photo_problems():
    from bubblelibre.scan import Flag, needs_retake
    unclear = lambda n, reason: [Flag(f"q{i}", reason, []) for i in range(n)]  # noqa: E731
    assert needs_retake(unclear(30, "ambiguous"), 50)          # synth-3012: mostly unclear marks
    assert needs_retake(unclear(5, "low_contrast"), 10)
    assert not needs_retake(unclear(30, "multiple"), 50)       # the student's double marks: a retake can't fix them
    assert not needs_retake(unclear(20, "erased") + unclear(1, "blank"), 50)
    assert not needs_retake(unclear(2, "ambiguous"), 4)        # small quiz: too few flags to blame the photo


def test_many_double_marks_are_flagged_not_refused(t):
    singles = [q.id for q in t.questions if q.read_rule == "single" and q.shape[0] == 1]
    res = scan(shoot(marked(t, {(qid, 0, c): "pencil" for qid in singles for c in (0, 1)}), seed=10), t)
    assert {f.question_id for f in res.flags if f.reason == "multiple"} == set(singles)


@pytest.mark.xfail(strict=True, reason="known silent error: the questions' area faded evenly has no local contrast "
                   "reference, and with few marks the fallback thresholds read a faded mark as blank. The markers "
                   "stay black here, so the washed-out sheet check (marker_ink, ADR-0005 2026-12-05) doesn't fire.")
def test_evenly_washed_out_sheet_never_silently_blank(t):
    img = marked(t, {("q1", 0, 0): "pencil", ("q42", 0, 2): "pencil"})
    qids = [q.id for q in t.questions if q.answer_type in ("options", "true_false", "multi_select", "ordinal_scale")]
    try:
        res = scan(shoot(washed_out(img, t, qids, keep=0.15), seed=10, shadow=False), t)
    except ScanError:
        return  # asking for a retake is an acceptable outcome
    assert res.responses["q1"] == "A" or "q1" in res.flagged()


def test_misaligned_page_asks_for_a_retake():
    """Shifts near the search limit mean the grid could have snapped to the neighbouring bubble: on real
    video frames (bent page, motion blur) every frame with silent errors had >= 16% of its questions
    shifted >= 2 mm, while 95% of clean frames had under 10% (corpus, 2026-11-03)."""
    from bubblelibre.scan import misaligned
    far, near = (17.0, 3.0), (2.0, -1.0)  # px at 8 px/mm: 2.1 mm and 0.25 mm
    assert misaligned({f"q{i}": far if i < 5 else near for i in range(50)})       # 10%
    assert not misaligned({f"q{i}": far if i < 4 else near for i in range(50)})   # 8%
    assert not misaligned({f"q{i}": (0.0, -15.0) for i in range(50)})              # 1.9 mm everywhere: fine


def test_fully_marked_row_keeps_its_place(t):
    """The shift search matches printed outlines. A row with every bubble shaded has dark insides, which the old
    kernel counted against the outline once blur closed the gap between mark and outline, so any edge nearby won
    and the row snapped ~3 mm onto paper: all four marks read as a confident [] (sheet-100 review, 2026-12-06)."""
    import cv2
    from bubblelibre.scan import PX_PER_MM, darkness_map, local_shifts
    size = (int(round(t.width_mm * PX_PER_MM)), int(round(t.height_mm * PX_PER_MM)))
    for seed in range(4):
        img = cv2.resize(marked(t, {("q31", 0, c): "pencil" for c in range(5)}, seed=seed), size, interpolation=cv2.INTER_AREA)
        dark = darkness_map(cv2.GaussianBlur(img, (0, 0), 0.5 * PX_PER_MM), t.bubble_d_mm)  # a soft phone photo
        dx, dy = local_shifts(dark, t)["q31"]
        assert max(abs(dx), abs(dy)) <= 2, seed


def stroke(img, t, a_mm, b_mm, gray=40, width_mm=0.8):
    import cv2
    ppm = DPI / 25.4
    cv2.line(img, tuple(int(v * ppm) for v in a_mm), tuple(int(v * ppm) for v in b_mm), gray,
             max(1, int(width_mm * ppm)), cv2.LINE_AA)
    return img


@pytest.mark.parametrize("qid, row, col", [("q31", 0, 0), ("q1", 0, 1)])
def test_pen_line_through_a_blank_bubble_is_not_a_mark(t, qid, row, col):
    """A line covers a band of the bubble: its mean darkness can pass for a mark, but a quarter of the inside
    is still paper. Not a solid mark: flag it, never read it (sheet-100 review, 2026-12-06)."""
    q = t.question(qid)
    img = marked(t, {(qid, row, 2): "pencil"} if q.read_rule == "multi" else {})
    x, y = q.centers[row, col]
    res = scan(shoot(stroke(img, t, (x - 3.2, y), (x + 3.2, y)), seed=11, shadow=False), t)  # ends in the gaps
    assert qid in res.flagged(), res.responses[qid]


def test_far_shift_that_changes_the_read_is_flagged(t, monkeypatch):
    """A local shift of 2 mm or more is a guess the search made (it can snap onto paper); when the question reads
    differently without it, flag it instead of trusting either read."""
    import sys
    scan_mod = sys.modules["bubblelibre.scan"]
    real = scan_mod.local_shifts
    monkeypatch.setattr(scan_mod, "local_shifts", lambda dark, tt: {**real(dark, tt), "q31": (24.0, 24.0)})
    res = scan(shoot(marked(t, {("q31", 0, c): "pencil" for c in range(5)}), seed=12, shadow=False), t)
    assert "q31" in res.flagged(), res.responses["q31"]


def test_far_shift_onto_paper_is_flagged_when_the_row_in_place_is_unsure(t, monkeypatch):
    """Snapped onto paper, a row reads a clean blank; read in place, its unsure mark reads None with a flag. Both
    values are None, so comparing values alone kept the snapped blank as sure (review of 7fd023d, 2026-12-07)."""
    import sys
    scan_mod = sys.modules["bubblelibre.scan"]
    real = scan_mod.local_shifts
    monkeypatch.setattr(scan_mod, "local_shifts", lambda dark, tt: {**real(dark, tt), "q1": (24.0, 24.0)})
    base = {(f"q{i}", 0, i % 4): "pencil" for i in range(2, 21)}
    res = scan(shoot(marked(t, {**base, ("q1", 0, 1): "erased"}, seed=1), seed=1, shadow=False), t)
    assert "q1" in res.flagged(), res.responses["q1"]


def test_faint_trace_in_a_multi_select_row_is_flagged(t):
    """A one-per-row question flags a ghost (a trace under `low`, ADR-0005); multi-select ignored it, so a mark under
    glare (hard synth, classic multi-select sheet, photo 64: B at 0.11 between ghost 0.10 and low 0.20) read as
    [A, C, D] instead of [A, B, C, D]."""
    from bubblelibre.scan import Thresholds, read_question
    th = Thresholds(empty=0.02, filled=0.52, ghost=0.10, low=0.20, high=0.35)
    q = t.question("q31")
    value, flags = read_question(q, np.array([[0.43, 0.11, 0.39, 0.38, 0.02]]), th)
    assert [(f.reason, f.cells, f.suggestion) for f in flags] == [("ambiguous", [(0, 1)], ["A", "C", "D"])]
    assert value is None
    assert read_question(q, np.array([[0.43, 0.05, 0.39, 0.38, 0.02]]), th) == (["A", "C", "D"], [])


def _px(v_mm):
    return int(round(v_mm * DPI / 25.4 * 16))  # cv2 fixed point, 4 fractional bits


def ring(img, c, r_mm, w_mm, gray=60):
    import cv2
    cv2.circle(img, (_px(c[0]), _px(c[1])), _px(r_mm), gray, max(1, int(round(w_mm * DPI / 25.4))), cv2.LINE_AA, 4)


def donut(img, c, hole_mm, gray=70, r_mm=2.0):
    import cv2
    cv2.circle(img, (_px(c[0]), _px(c[1])), _px(r_mm), gray, -1, cv2.LINE_AA, 4)
    cv2.circle(img, (_px(c[0]), _px(c[1])), _px(hole_mm / 2), 255, -1, cv2.LINE_AA, 4)


def tick(img, c, gray=50, w=0.6):
    stroke(img, None, (c[0] - 1.4, c[1]), (c[0] - 0.4, c[1] + 1.2), gray, w)
    stroke(img, None, (c[0] - 0.4, c[1] + 1.2), (c[0] + 1.6, c[1] - 1.5), gray, w)


def cross(img, c, gray=50, s=1.5, w=0.6):
    stroke(img, None, (c[0] - s, c[1] - s), (c[0] + s, c[1] + s), gray, w)
    stroke(img, None, (c[0] - s, c[1] + s), (c[0] + s, c[1] - s), gray, w)


NOT_SHADED = {
    "thin ring": lambda img, c: ring(img, c, 1.75, 0.35),
    "ring near the outline": lambda img, c: ring(img, c, 1.95, 0.35),
    "thick ring": lambda img, c: ring(img, c, 1.6, 0.8),
    "light ring": lambda img, c: ring(img, c, 1.75, 0.35, gray=125),
    "donut 1 mm": lambda img, c: donut(img, c, 1.0),
    "donut 1.5 mm": lambda img, c: donut(img, c, 1.5),
    "donut 2 mm": lambda img, c: donut(img, c, 2.0),
    "donut 2.5 mm": lambda img, c: donut(img, c, 2.5, r_mm=2.1),
    "cross": cross,
    "tick": tick,
    "light ring hugging the outline": lambda img, c: ring(img, c, 2.0, 0.3, gray=110),
    "circle round the outside": lambda img, c: ring(img, c, 2.9, 0.35),
    "light circle round the outside": lambda img, c: ring(img, c, 2.7, 0.35, gray=110),
    "wide-pen cross": lambda img, c: cross(img, c, gray=40, s=1.3, w=0.8),
    "wide-pen tick": lambda img, c: tick(img, c, gray=40, w=0.8),
}
NEVER_READ = {"cross", "tick", "wide-pen cross", "wide-pen tick"}  # the owner's call, 2026-12-07: the teacher decides
CIRCLED_IN = [("q1", 0, 1, "B"), ("q31", 0, 1, ["B", "D"]), ("student_id", 7, 5, "123457")]


@pytest.mark.parametrize("kind", NOT_SHADED)
@pytest.mark.parametrize("seed", range(2))
def test_circled_or_unshaded_mark_is_never_a_sure_blank(t, kind, seed):
    """Fill scores sample the inner 60% of the radius: a bubble circled inside its outline, or shaded around a white
    middle, left that disk paper and read as a sure blank (ADR-0005, review of c9f40c1). It is flagged, or read
    as the mark it is; never a blank. An X or a tick is always flagged: it may mean "not this one"."""
    marks = {("student_id", d, c): "pencil" for c, d in enumerate([1, 2, 3, 4, 5])} | {("q31", 0, 3): "pencil"}
    img = marked(t, marks, seed=seed)
    for qid, r, c, _ in CIRCLED_IN:
        NOT_SHADED[kind](img, t.question(qid).centers[r, c])
    res = scan(shoot(img, seed=seed, shadow=False), t)
    for qid, _, _, want in CIRCLED_IN:
        assert qid in res.flagged() or (kind not in NEVER_READ and res.responses[qid] == want), (qid, res.responses[qid])


def test_circled_bubble_says_so(t):
    """A bubble circled, not shaded, gets its own reason, naming the cell, so the check screen can say what it saw."""
    img = marked(t, {("q2", 0, 0): "pencil"})
    ring(img, t.question("q1").centers[0, 1], 1.75, 0.35)
    res = scan(shoot(img, seed=3, shadow=False), t)
    assert [(f.reason, f.cells) for f in res.flags if f.question_id == "q1"] == [("circled", [(0, 1)])]
    assert "q2" not in res.flagged() and res.responses["q2"] == "A"


@pytest.mark.parametrize("kind, reason", [("wide-pen cross", "stroke"), ("wide-pen tick", "stroke"),
                                          ("circle round the outside", "circled")])
def test_cross_tick_and_outside_circle_say_so(t, kind, reason):
    """An X or a tick gets its own reason, and a loop round the outside of the outline is circled too, so the check
    screen can say what it saw (ADR-0005, 2026-12-07). The suggestion leaves the X out: never read on its own."""
    img = marked(t, {("q2", 0, 0): "pencil", ("q31", 0, 3): "pencil"})
    NOT_SHADED[kind](img, t.question("q1").centers[0, 1])
    NOT_SHADED[kind](img, t.question("q31").centers[0, 1])
    res = scan(shoot(img, seed=3, shadow=False), t)
    got = {f.question_id: (f.reason, f.cells, f.suggestion) for f in res.flags}
    assert got["q1"] == (reason, [(0, 1)], None)
    assert got["q31"] == (reason, [(0, 1)], ["D"])
    assert "q2" not in got and res.responses["q2"] == "A"


@pytest.mark.parametrize("quarter, lightest, unsure", [(0.53, 0.5, True), (0.5, 0.33, True), (0.57, 0.5, False)])
def test_stroke_bar_is_the_stricter_one(quarter, lightest, unsure):
    """The owner's call, 2026-12-07: an X or tick is caught at p25 under 0.55 of the ink (p90) or a sector of the
    inside under 0.35 of the darkest, trading 4.07% of hand-shaded half-kit questions flagged for fewer wide-pen X
    marks read as shading (ADR-0005). It only ever turns a mark unsure, never a blank."""
    from bubblelibre.scan import Thresholds, solid_marks
    th = Thresholds(empty=0.05, filled=0.8, ghost=0.1, low=0.2, high=0.5)
    sectors = np.linspace(lightest, 1.0, 12).reshape(1, 1, 12)
    out = solid_marks({"q": np.array([[0.7]])}, {"q": np.array([[quarter]])}, {"q": np.array([[1.0]])},
                      {"q": sectors}, th)["q"][0, 0]
    assert out == ((th.low + th.high) / 2 if unsure else 0.7)
