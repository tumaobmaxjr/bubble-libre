"""Realistic phone-photo distortions (synth.Distortion) and the scan behaviour they exercise.

Small DPI and photo size, like test_engine.py, to keep the suite fast.
"""

import dataclasses
import json
from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, load, scan
from bubblelibre.scan import Thresholds, read_question
from bubblelibre.render import render
from bubblelibre.synth import Distortion, bend_sheet, fill, photograph, sample_distortion
from bubblelibre.layout import layout_sheet
from bubblelibre.template import Question, from_dict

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


SHEETS = Path(__file__).parent.parent / "sheets"
HALF_20 = {"id": 11, "name": "A/B", "per_page": 2, "letters": False,
           "sections": [{"type": "options", "options": 4, "count": 20}]}


@pytest.mark.parametrize("spec, seed, k, qid, want", [
    (HALF_20, 1, 187, "q2", "D"),                                           # half sheet, glare 136
    (json.loads((SHEETS / "50-abcd.json").read_text()), 1, 183, "q25", "B"),  # format 1, glare 126
])
def test_faint_mark_in_clipped_glare_is_never_read_as_blank(spec, seed, k, qid, want):
    """Glare clipped a faint mark to paper white (pixels equal an empty bubble's); outlines stay dark,
    so outline contrast can't see it. The clipped highlight flags its questions low_contrast; here the
    spot covers so many that the photo is refused (it read the mark as a confident blank before)."""
    t = from_dict(layout_sheet(spec))
    rng = np.random.default_rng([seed, k])  # the tools/letters_ab.py photo stream
    filled = fill(t, rng, dpi=200, hard=True)
    photo = photograph(filled.image, rng, size=(2000, 1500), realism="hard", dpi=200)
    assert filled.labels[qid] == want
    with pytest.raises(ScanError, match="too unclear"):
        scan(photo, t)


def _faint_glare_case(spec, k, qid):
    t = from_dict(layout_sheet(spec))
    rng = np.random.default_rng([1, k])  # the tools/letters_ab.py photo stream
    filled = fill(t, rng, dpi=200, hard=True)
    assert filled.labels[qid] is not None and qid in filled.expect_flags  # the planted faint mark
    return t, filled, rng


def _never_silent(photo, t, filled):
    """Refused, or read with every unflagged answer right."""
    try:
        res = scan(photo, t)
    except ScanError:
        return
    flagged = res.flagged()
    assert [q for q, want in filled.labels.items() if q not in flagged and res.responses[q] != want] == []


@pytest.mark.parametrize("glare", ["whole sheet", "centred spot"])
@pytest.mark.parametrize("spec, k, qid", [(HALF_20, 187, "q2"), (json.loads((SHEETS / "50-abcd.json").read_text()), 183, "q25")])
def test_glare_over_every_question_never_reads_a_clipped_faint_mark_as_blank(spec, k, qid, glare):
    """Light added on top of paper and ink over the whole sheet, or a spot centred on it: every question is
    clipped, so the white-sheet exception must not apply (the markers are lifted, or the margins are not white)."""
    t, filled, rng = _faint_glare_case(spec, k, qid)
    photo = photograph(filled.image, rng, size=(2000, 1500), dpi=200, distortion=Distortion(sheet_px=1200))
    h, w = photo.shape[:2]  # the sheet sits about mid-photo
    yy, xx = np.mgrid[0:h, 0:w]
    lift = 110.0 if glare == "whole sheet" else 130 * np.exp(-((xx - w / 2) ** 2 + (yy - h / 2) ** 2) / (2 * (0.25 * min(h, w)) ** 2))
    glared = np.clip(photo + np.atleast_3d(lift), 0, 255).astype(np.uint8)  # light on top, clipped by the sensor
    photo = cv2.imdecode(cv2.imencode(".jpg", glared, [cv2.IMWRITE_JPEG_QUALITY, 85])[1], cv2.IMREAD_COLOR)
    _never_silent(photo, t, filled)


@pytest.mark.parametrize("spec, k, qid, gain, glare", [(HALF_20, 187, "q2", 2.0, True),
                                                       (json.loads((SHEETS / "50-abcd.json").read_text()), 183, "q25", 3.0, False)])
def test_an_overexposed_photo_never_reads_a_clipped_faint_mark_as_blank(spec, k, qid, gain, glare):
    """Exposure is a gain, not light on top: the markers stay black and the margins clip, like a white sheet,
    but faint marks clip to paper white too. The outlines' grey edges are lifted, so it is not a white sheet."""
    t, filled, rng = _faint_glare_case(spec, k, qid)
    rd = np.random.default_rng()
    rd.bit_generator.state = rng.bit_generator.state
    rd.random()  # the photo's own distortions, without its glare spot
    d = None if glare else dataclasses.replace(sample_distortion(rd, "hard"), glare=0.0)
    photo = photograph(filled.image, rng, size=(2000, 1500), realism="hard", distortion=d, dpi=200, exposure=gain)
    _never_silent(photo, t, filled)


@pytest.mark.parametrize("spec, k, qid", [(HALF_20, 187, "q2"), (json.loads((SHEETS / "50-abcd.json").read_text()), 183, "q25")])
def test_a_warm_white_balance_does_not_hide_the_clipped_plateau(spec, k, qid):
    """Blue x0.75 drops the grey clipped plateau ~10 levels under JPEG overshoot; red stays at the ceiling."""
    t, filled, rng = _faint_glare_case(spec, k, qid)
    photo = photograph(filled.image, rng, size=(2000, 1500), realism="hard", dpi=200, tint=(0.75, 0.95, 1.0))
    with pytest.raises(ScanError, match="too unclear"):
        scan(photo, t)


def _aligned(t, value, ink=0, outline=0):
    """An aligned sheet at `value` with corner squares at `ink` and bubble outlines at `outline`."""
    from bubblelibre.scan import PX_PER_MM
    a = np.full((int(t.height_mm * PX_PER_MM), int(t.width_mm * PX_PER_MM)), value, np.uint8)
    for q in t.questions:
        for x, y in (q.centers.reshape(-1, 2) * PX_PER_MM).astype(int):
            cv2.circle(a, (int(x), int(y)), int(t.bubble_d_mm / 2 * PX_PER_MM), outline, 2)
    for sq in t.marker_squares_mm().values():  # corner squares
        (x0, y0), (x1, y1) = (sq.min(0) * PX_PER_MM).astype(int), (sq.max(0) * PX_PER_MM).astype(int)
        a[y0:y1, x0:x1] = ink
    return a


def test_clipped_flags_only_questions_on_the_blown_highlight(t):
    from bubblelibre.scan import PX_PER_MM, clipped
    aligned = _aligned(t, 200)
    q = next(q for q in t.questions if q.shape == (1, 4))
    x, y = q.centers[0, 0] * PX_PER_MM
    r = int(t.bubble_d_mm * PX_PER_MM)
    aligned[int(y) - r : int(y) + r, int(x) - r : int(x) + r] = 252  # one bubble clipped (JPEG max 254)
    out = clipped(aligned, 254, t, {})  # 1 bubble of 4 = 25% of the question's inside pixels
    assert out[q.id] and not any(v for k, v in out.items() if k != q.id)
    assert not any(clipped(aligned, 256, t, {}).values())  # 252 < 256 - 3: below the ceiling band


def test_the_ceiling_is_the_clipped_plateau_not_jpeg_overshoot_above_it():
    from bubblelibre.scan import plateau
    assert plateau(np.array([240, 248, 250, 250, 250, 250, 252, 255, 255, 120], np.uint8)) == 250


def test_white_sheet_exception_needs_white_margins_and_black_markers(t):
    from bubblelibre.scan import clipped
    white = _aligned(t, 255)  # a scan or a clean render: nothing flagged
    assert not any(clipped(white, 255, t, {}).values())
    lifted = white.copy()
    lifted[lifted == 0] = 120  # glare over the whole sheet lifts the black markers too: every question flagged
    assert all(clipped(lifted, 255, t, {}).values())
    spot = white.copy()
    spot[:, : spot.shape[1] // 2] = 230  # half the paper below the clip band: a highlight, not white paper,
    spot[white == 0] = 0                 # so the clipped half's questions are flagged
    assert any(clipped(spot, 255, t, {}).values())


@pytest.mark.parametrize("ink, white", [(20, True), (50, False)])
def test_white_sheet_needs_markers_darker_than_black_ink(t, ink, white):
    from bubblelibre.scan import white_sheet
    assert white_sheet(_aligned(t, 255, ink=ink), 255, t) is white  # BLACK_INK = 40 sits between


@pytest.mark.parametrize("dimmed, white", [(1, True), (3, False)])
def test_white_sheet_needs_nine_tenths_of_the_margins_clipped(t, dimmed, white):
    from bubblelibre.scan import white_sheet
    a = _aligned(t, 255)
    a.ravel()[(np.arange(a.size) % 20 < dimmed) & (a.ravel() == 255)] = 230  # 5% or 15% of the paper below the band
    assert white_sheet(a, 255, t) is white  # WHITE_MARGIN = 0.9 sits between 0.85 and 0.95


def test_overexposure_is_not_a_white_sheet(t):
    """A gain keeps black markers black and clips the paper, but lifts the outlines' grey: faint marks are gone."""
    from bubblelibre.scan import clipped, white_sheet
    gained = _aligned(t, 255, outline=220)
    assert not white_sheet(gained, 255, t)
    assert all(clipped(gained, 255, t, {}).values())
