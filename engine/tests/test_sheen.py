"""Pencil sheen: graphite shines under a lamp, so marks look lighter in one part of the sheet, and the middle of a
fill can look lighter than its rim (ADR-0005, 2026-12-09). Only synthetic sheets and numbers here: no real photos."""

import numpy as np
import pytest

from bubblelibre import load, scan
from bubblelibre.scan import BLOCK_GAP, Thresholds, block_thresholds, solid_marks
from bubblelibre.synth import draw_mark
from bubblelibre.render import render

from test_engine import DPI, TEMPLATES, cross, flags_by_q, shoot, tick

SHEET = Thresholds(empty=0.04, filled=0.56, ghost=0.118, low=0.222, high=0.378)  # a dark ID set it (139155)


@pytest.fixture(scope="module")
def t():
    return load(TEMPLATES / "sample-quiz.json")


def answer_block(marks=17, mark=0.17, empty=0.03, noise=0.004, n=80, seed=0, spread=0.03):
    rng = np.random.default_rng(seed)
    s = empty + rng.normal(0, noise, n)
    s[:marks] = mark + rng.normal(0, spread, marks)
    return s


def test_light_block_reads_with_its_own_thresholds():
    """The Realme sheen photos: answers 0.11-0.26, empties near 0.03, the ID at 0.55 set the sheet's bar."""
    own = block_thresholds(answer_block(), 20, SHEET)
    assert own is not SHEET
    assert own.high < 0.13 and own.ghost > 0.045


@pytest.mark.parametrize("why, scores, expected", [
    ("most rows unanswered: two smudges are no marks' cluster", answer_block(marks=2), 20),
    ("marks hardly darker than paper", answer_block(mark=0.03 + 0.9 * BLOCK_GAP, noise=0.001, spread=0.002), 20),
    ("empties as noisy as the gap", answer_block(noise=0.03), 20),
    ("the block's marks are darker than the sheet's", answer_block(mark=0.7), 20),
])
def test_block_keeps_the_sheet_thresholds(why, scores, expected):
    assert block_thresholds(scores, expected, SHEET) is SHEET, why


def test_block_thresholds_are_the_sheet_rule_on_the_block():
    """Same shares of the block's own empty-to-mark gap as the sheet's, without the absolute floors."""
    s = answer_block()
    own = block_thresholds(s, 20, SHEET)
    gap = own.filled - own.empty
    assert (own.ghost, own.low, own.high) == pytest.approx((own.empty + 0.15 * gap, own.empty + 0.35 * gap,
                                                            own.empty + 0.65 * gap))


TH = Thresholds(empty=0.05, filled=0.8, ghost=0.1, low=0.2, high=0.5)


@pytest.mark.parametrize("middle, unsure", [
    (0.5, False),   # rim-heavy fill, the middle shining but inked: the mark
    (0.12, False),  # lighter middle, still at 0.6 of `low`
    (0.09, True),   # a paper middle (under MIDDLE_INK of `low`): a donut, flagged
    (0.9, True),    # darkest in the middle: an X crosses there
])
def test_light_middle_is_shine_not_a_stroke(middle, unsure):
    """The STROKE clause (a quarter of the inside under 0.55 of the ink) skips a fill whose middle is its lightest
    part and still inked: an X is darkest where its arms cross (owner, 2026-12-09)."""
    out = solid_marks({"q": np.array([[0.7]])}, {"q": np.array([[0.3]])}, {"q": np.array([[1.0]])},
                      {"q": np.linspace(0.5, 1.0, 12).reshape(1, 1, 12)}, TH,
                      {"q": np.array([[middle]])})["q"][0, 0]
    assert out == ((TH.low + TH.high) / 2 if unsure else 0.7)


def test_light_middle_never_skips_the_tick_or_low_quarter_clauses():
    sectors = np.linspace(0.2, 1.0, 12).reshape(1, 1, 12)  # one side nearly paper: a tick
    for quarter, sec in ((0.3, sectors), (0.1, np.linspace(0.5, 1.0, 12).reshape(1, 1, 12))):
        out = solid_marks({"q": np.array([[0.7]])}, {"q": np.array([[quarter]])}, {"q": np.array([[1.0]])},
                          {"q": sec}, TH, {"q": np.array([[0.5]])})["q"][0, 0]
        assert out == (TH.low + TH.high) / 2


def shiny(img, c, t, keep, rng, kind="pencil"):
    """A pencil mark whose ink keeps only `keep` of its darkness, patchily (lamp light off the graphite)."""
    before = img.copy()
    draw_mark(img, c, t, DPI, kind, rng)
    ink = before.astype(np.float32) - img.astype(np.float32)
    f = keep * rng.uniform(0.6, 1.0, img.shape).astype(np.float32)
    np.copyto(img, np.clip(before - ink * f, 0, 255).astype(np.uint8), where=ink > 0)


@pytest.mark.parametrize("seed", range(3))
def test_shiny_answers_under_a_dark_id_read(t, seed):
    """The owner's sheet on the bed under a lamp: the ID shaded dark, every answer shining. It used to be refused
    ("most marks unclear"); now the answers read, or are flagged, and never read wrong or blank."""
    rng = np.random.default_rng(seed)
    img = render(t, DPI)
    for c, d in enumerate([0, 0, 5, 2, 0, 2]):
        draw_mark(img, t.question("student_id").centers[d, c], t, DPI, "pen", rng)
    want = {}
    for i in range(1, 21):
        col = int(rng.integers(4))
        shiny(img, t.question(f"q{i}").centers[0, col], t, 0.45, rng)
        want[f"q{i}"] = "ABCD"[col]
    cross(img, t.question("q21").centers[0, 0])
    res = scan(shoot(img, seed=seed, shadow=False), t)
    flagged = res.flagged()
    assert res.responses["student_id"] == "005202"
    assert all(q in flagged or res.responses[q] == w for q, w in want.items())
    assert sum(q not in flagged for q in want) >= 15
    assert "q21" in flagged


@pytest.mark.parametrize("seed", range(2))
def test_fill_with_a_shining_middle_reads_as_the_mark(t, seed):
    """The realme ID: a pencil fill heavier at the rim, its middle lighter (light off the graphite, no hole)."""
    import cv2
    rng = np.random.default_rng(seed)
    img = render(t, DPI)
    ppm = DPI / 25.4
    digits = [1, 2, 3, 4, 5, 6]
    for c, d in enumerate(digits):
        x, y = t.question("student_id").centers[d, c] * ppm
        cv2.circle(img, (int(x), int(y)), int(1.9 * ppm), 70, -1, cv2.LINE_AA)
        cv2.circle(img, (int(x), int(y)), int(0.85 * ppm), 175, -1, cv2.LINE_AA)  # inked, lighter: not paper
    for kind, fn in (("q1", cross), ("q2", tick)):
        fn(img, t.question(kind).centers[0, 1])
    res = scan(shoot(img, seed=seed, shadow=False), t)
    assert res.responses["student_id"] == "123456" and "student_id" not in res.flagged()
    assert {"q1", "q2"} <= set(flags_by_q(res))


@pytest.mark.parametrize("scores", [[], [0.2], [0.2] * 40])
def test_block_without_a_split_keeps_the_sheet_thresholds(scores):
    assert block_thresholds(np.array(scores), 20, SHEET) is SHEET
