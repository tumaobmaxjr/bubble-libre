"""Realistic phone-photo distortions (synth.Distortion) and the scan behaviour they exercise.

Small DPI and photo size, like test_engine.py, to keep the suite fast.
"""

from pathlib import Path

import numpy as np
import pytest

from bubblelibre import ScanError, load, scan
from bubblelibre.scan import Thresholds, read_question
from bubblelibre.render import render
from bubblelibre.synth import Distortion, bend_sheet, fill, photograph, sample_distortion
from bubblelibre.template import Question

TEMPLATES = Path(__file__).parent.parent / "templates"
DPI = 200
PHOTO = (2000, 2700)


@pytest.fixture(scope="module")
def t():
    return load(TEMPLATES / "sample-quiz.json")


def test_basic_draws_nothing_and_adds_no_distortion():
    rng = np.random.default_rng(3)
    before = rng.bit_generator.state
    d = sample_distortion(rng, "basic")
    assert d == Distortion()
    assert rng.bit_generator.state == before


def test_unknown_realism_is_rejected():
    with pytest.raises(ValueError, match="realism"):
        sample_distortion(np.random.default_rng(0), "extreme")


def test_hard_samples_stay_within_phone_plausible_ranges():
    for seed in range(20):
        d = sample_distortion(np.random.default_rng(seed), "hard")
        assert 1.5 <= d.curl_mm <= 2.5
        assert d.curl_axis in ("x", "y") and d.curl_sign in (-1.0, 1.0)
        assert abs(d.lens_k) <= 0.02
        assert 1100 <= d.sheet_px <= 1400
        assert d.glare == 0.0 or 60 <= d.glare <= 140


def test_basic_photograph_is_unchanged_by_the_new_options(t):
    filled = fill(t, np.random.default_rng(11), dpi=DPI)
    a = photograph(filled.image, np.random.default_rng(12), size=PHOTO)
    b = photograph(filled.image, np.random.default_rng(12), size=PHOTO, realism="basic")
    assert np.array_equal(a, b)


def test_curl_needs_the_sheet_resolution(t):
    img = render(t, DPI)
    with pytest.raises(ValueError, match="dpi"):
        photograph(img, np.random.default_rng(0), size=PHOTO, distortion=Distortion(curl_mm=2.0))


def test_bend_is_zero_at_the_page_edges_and_peaks_mid_page():
    # dpi 254 is 10 px per mm, so a 2 mm bend moves mid-page content by 20 px
    d = Distortion(curl_mm=2.0, curl_axis="x", curl_sign=1.0)
    probe = np.full((400, 600), 255, np.uint8)
    probe[200, 300] = 0   # mid-page: displaced by the full bend
    probe[200, 1] = 0     # near the left edge: displaced by ~0
    out = bend_sheet(probe, d, dpi=254)
    mid = np.where(out[:, 300] < 128)[0]
    edge = np.where(out[:, 1] < 128)[0]
    assert mid.size and abs(mid[0] - 220) <= 1  # 200 + 20 px down
    assert edge.size and abs(edge[0] - 200) <= 1


BENDS = [("x", 1.0), ("y", -1.0), ("y", 1.0)]


@pytest.mark.parametrize("axis,sign", BENDS)
def test_page_bend_of_2_mm_reads_exactly(t, axis, sign):
    rng = np.random.default_rng(21)
    filled = fill(t, rng, dpi=DPI)
    d = Distortion(curl_mm=2.0, curl_axis=axis, curl_sign=sign)
    res = scan(photograph(filled.image, rng, size=PHOTO, distortion=d, dpi=DPI), t)
    flagged = res.flagged()
    wrong = [q for q, want in filled.labels.items() if q not in flagged and res.responses[q] != want]
    assert wrong == []


@pytest.mark.parametrize("axis,sign", BENDS)
def test_page_bend_of_2_5_mm_asks_for_a_retake(t, axis, sign):
    """Synthetic 2.5 mm bends used to read, but on real video frames shifts past 2 mm misread whole
    columns, so a page this bent is refused (scan.misaligned)."""
    rng = np.random.default_rng(21)
    filled = fill(t, rng, dpi=DPI)
    d = Distortion(curl_mm=2.5, curl_axis=axis, curl_sign=sign)
    with pytest.raises(ScanError, match="doesn't line up"):
        scan(photograph(filled.image, rng, size=PHOTO, distortion=d, dpi=DPI), t)


@pytest.mark.parametrize("seed", [32, 33])  # pencil, pen; 31 is a bent page now refused for a retake
def test_hard_photos_have_no_silent_errors(t, seed):
    rng = np.random.default_rng(seed)
    filled = fill(t, rng, dpi=DPI, ink="pen" if seed % 2 else "pencil", hard=True)
    photo = photograph(filled.image, rng, size=PHOTO, realism="hard", dpi=DPI)
    res = scan(photo, t)
    flagged = res.flagged()
    for qid, want in filled.labels.items():
        if qid in flagged:
            continue
        assert res.responses[qid] == want, qid


def test_faint_lone_mark_is_flagged_not_read_as_blank():
    q = Question(id="qx", label="", answer_type="options", read_rule="single", row_labels=["1"],
                 col_labels=["A", "B", "C", "D"], centers=np.zeros((1, 4, 2)), required=False)
    th = Thresholds(empty=0.05, filled=0.4, ghost=0.10, low=0.20, high=0.30)
    _, flags = read_question(q, np.array([[0.02, 0.15, 0.03, 0.02]]), th)
    assert [(f.reason, f.suggestion) for f in flags] == [("ambiguous", "B")]


def test_clean_blank_row_still_reads_blank():
    q = Question(id="qx", label="", answer_type="options", read_rule="single", row_labels=["1"],
                 col_labels=["A", "B", "C", "D"], centers=np.zeros((1, 4, 2)), required=False)
    th = Thresholds(empty=0.05, filled=0.4, ghost=0.10, low=0.20, high=0.30)
    value, flags = read_question(q, np.array([[0.02, 0.03, 0.04, 0.02]]), th)
    assert value is None and flags == []
