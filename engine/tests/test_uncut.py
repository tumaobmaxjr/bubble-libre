"""Uncut multi-up pages and mixed copies are refused, never read (half-page sheets spec, "Uncut photos")."""

import itertools
import json
from pathlib import Path

import cv2
import numpy as np
import pytest

import sys
from bubblelibre import synth
from bubblelibre.evaluate import evaluate_dir
from bubblelibre.layout import layout_sheet
from bubblelibre.render import render, render_page
from bubblelibre.scan import (MAX_MARKER_FIT_MM, MarkerFit, ScanError, UncutSheet, detect_markers,
                              identify_template, marker_fit_mm, marker_homography, scan)
from bubblelibre.template import from_dict, load

DPI = 200
HALF = from_dict(layout_sheet({"id": 11, "name": "Half", "per_page": 2,
                               "sections": [{"type": "options", "options": 4, "count": 20}]}))
CORPUS = Path(__file__).parent.parent.parent / "corpus"


def _quarter():
    """A format-2 quarter sheet built by hand: layout refuses 4 per page until Task 11."""
    doc = layout_sheet({"id": 12, "name": "Q", "per_page": 2, "sections": [{"type": "options", "options": 4,
                                                                            "count": 10}]})
    sid, answers = doc["blocks"]
    doc.update(page={"width_mm": 105, "height_mm": 148.5}, print={"paper": "a4", "per_page": 4},
               name_field={**doc["name_field"], "w_mm": 75},
               blocks=[{**sid, "x_mm": 19}, {**answers, "x_mm": 70, "y_mm": 57}])
    return from_dict(doc)


QUARTER = _quarter()


def _filled(t, seed):
    return synth.fill(t, np.random.default_rng(seed), dpi=DPI)


def _page(t, top=None):
    """The printed A4 page (with its cut line), optionally with a filled sheet over the top copy."""
    page = render_page(t, DPI)
    if top is not None:
        page[:top.shape[0]] = top
    return page


def _photo(img, seed, **kw):
    return synth.photograph(img, np.random.default_rng(seed), rotate180=False, **kw)


def _paint_white(img, t, corners, y_off_mm):
    ppm = DPI / 25.4
    for c in corners:
        (x0, y0), (x1, y1) = t.marker_squares_mm()[c][0], t.marker_squares_mm()[c][2]
        img[int((y0 + y_off_mm - 1) * ppm):int((y1 + y_off_mm + 1) * ppm), int((x0 - 1) * ppm):int((x1 + 1) * ppm)] = 255


def test_uncut_page_photo_is_refused_cut_first():
    page = _page(HALF, _filled(HALF, 1).image)
    with pytest.raises(UncutSheet, match="^Cut the sheet in half first$"):
        scan(_photo(page, 3), HALF)


def test_uncut_page_outer_corners_only_refused():
    page = _page(HALF, _filled(HALF, 1).image)
    _paint_white(page, HALF, (2, 3), 0)          # the top copy's bottom markers
    _paint_white(page, HALF, (0, 1), HALF.height_mm)  # the bottom copy's top markers
    photo = _photo(page, 4)
    markers = detect_markers(photo[..., 0])
    assert len(markers) == 4
    H, used = marker_homography(HALF, markers)
    assert MAX_MARKER_FIT_MM == 2.0 and marker_fit_mm(HALF, used, H) > 1.5 * MAX_MARKER_FIT_MM  # ADR-0009: 1.5x margin
    with pytest.raises(MarkerFit, match="retake with all four corner squares in view"):
        scan(photo, HALF)


def _copy_offsets(t):
    w, h = t.width_mm, t.height_mm
    return [(0, 0), (0, h)] if t.per_page == 2 else [(0, 0), (w, 0), (0, h), (w, h)]


# photo px <- page mm: flat (straight down, 10 px/mm) and a strong perspective
VIEWS = {"flat": np.diag([10.0, 10.0, 1.0]),
         "tilted": np.array([[9.0, 2.5, 300.0], [-1.5, 7.0, 400.0], [6e-4, 1.2e-3, 1.0]])}


def _fits(t, view, rng):
    """Marker fit of every choice of copy per corner: (single copies, mixes)."""
    squares, ids = t.marker_squares_mm(), t.marker_ids()
    singles, mixes = [], []
    for choice in itertools.product(_copy_offsets(t), repeat=4):
        markers = []
        for c, (ox, oy) in enumerate(choice):
            px = np.c_[squares[c] + [ox, oy], np.ones(4)] @ VIEWS[view].T
            # corner noise in photo px, after the view: before it, a homography would cancel the view
            markers.append((ids[c], px[:, :2] / px[:, 2:] + rng.normal(0, 0.3, (4, 2))))
        H, used = marker_homography(t, markers)
        (singles if len(set(choice)) == 1 else mixes).append(marker_fit_mm(t, used, H))
    return singles, mixes


@pytest.mark.parametrize("view", VIEWS)
@pytest.mark.parametrize("t", [HALF, QUARTER], ids=["2 per page", "4 per page"])
def test_every_mix_of_copies_fails_marker_fit(t, view):
    singles, mixes = _fits(t, view, np.random.default_rng(0))
    print(f"\n{t.per_page} per page, {view}: single copy max {max(singles):.3f} mm, "
          f"{len(mixes)} mixes min {min(mixes):.2f} mm")
    assert len(singles) == t.per_page and len(mixes) == t.per_page ** 4 - t.per_page
    assert max(singles) < 0.3
    assert MAX_MARKER_FIT_MM == 2.0 and min(mixes) > 1.5 * MAX_MARKER_FIT_MM  # ADR-0009: 1.5x margin


def test_one_copy_in_a_low_res_frame_fits():
    """A 720x400 video frame gives about 1.3 px per mm: corner noise there is near 0.5 mm, and a fit that
    drops a whole marker as an outlier extrapolates it many mm off (the gate's 4.58% marker-fit refusals)."""
    squares, ids = HALF.marker_squares_mm(), HALF.marker_ids()
    view = np.diag([1.3, 1.3, 1.0])
    fits = []
    for seed in range(50):
        rng = np.random.default_rng(seed)
        markers = []
        for c in range(4):
            px = np.c_[squares[c], np.ones(4)] @ view.T
            markers.append((ids[c], px[:, :2] / px[:, 2:] + rng.normal(0, 0.4, (4, 2))))
        H, used = marker_homography(HALF, markers)
        fits.append(marker_fit_mm(HALF, used, H))
    assert max(fits) < MAX_MARKER_FIT_MM


def test_one_copy_in_view_reads_like_cut_half():
    top = _filled(HALF, 5)
    page = _page(HALF, top.image)
    crop = page[:int((HALF.height_mm + 10) * DPI / 25.4)]
    res = scan(_photo(crop, 7), HALF)
    assert res.flags == [] and res.responses == top.labels
    assert res.marker_fit_mm < 0.7


def test_two_cut_halves_side_by_side_refused():
    pair = np.hstack([_filled(HALF, 8).image, _filled(HALF, 9).image])
    with pytest.raises(UncutSheet):
        scan(_photo(pair, 10, size=(4000, 3000)), HALF)


def test_quarter_uncut_message():
    page = render_page(QUARTER, DPI)
    with pytest.raises(UncutSheet, match="^Cut the page into 4 first$"):
        scan(_photo(page, 11), QUARTER)


@pytest.mark.parametrize("off_mm", [5, 10])
def test_full_page_with_one_bad_marker_corner_is_refused(monkeypatch, off_mm):
    """The least-squares fit has no outlier rejection: one corner off (glare, a partly hidden marker) pulls the
    whole page, and on real full-page frames 10 mm read 2 silent errors before the check ran on every format."""
    full = from_dict(layout_sheet({"id": 13, "name": "Full", "sections": [{"type": "options", "options": 4,
                                                                         "count": 20}]}))
    filled = _filled(full, 12)
    photo = _photo(filled.image, 13)
    res = scan(photo, full)
    assert res.responses == filled.labels and res.marker_fit_mm < 0.7
    mod = sys.modules["bubblelibre.scan"]  # the package exports the function scan
    real = mod.detect_markers

    def one_corner_off(gray):
        markers = [(m, p.copy()) for m, p in real(gray)]
        p = markers[0][1]
        p[2] += (p[2] - p[0]) / np.linalg.norm(p[2] - p[0]) * off_mm * np.linalg.norm(p[1] - p[0]) / 12.0
        return markers
    monkeypatch.setattr(mod, "detect_markers", one_corner_off)
    with pytest.raises(MarkerFit):
        scan(photo, full)


def test_corner_borrowed_from_another_sheet_of_the_quiz_is_refused():
    """Two full pages of one quiz on the desk: the near one's bottom right corner is cut off, and only that corner of
    the far one decodes. The four ids are right, so only the marker fit can tell (corpus: s02-myphone-lamp-f015)."""
    full = from_dict(layout_sheet({"id": 15, "name": "Full", "sections": [{"type": "options", "options": 4,
                                                                         "count": 20}]}))
    far, near = _filled(full, 16).image, _filled(full, 17).image
    _paint_white(far, full, (0, 1, 3), 0)
    _paint_white(near, full, (2,), 0)
    photo = _photo(np.vstack([far, near]), 18, size=(3000, 4000))
    markers = detect_markers(photo[..., 0])
    assert sorted(mid for mid, _ in markers) == sorted(full.marker_ids().values())
    with pytest.raises(MarkerFit, match="retake with all four corner squares in view"):
        scan(photo, full)


def test_repeated_markers_of_a_full_page_keep_the_old_message():
    full = from_dict(layout_sheet({"id": 14, "name": "Full", "sections": [{"type": "options", "options": 4,
                                                                         "count": 20}]}))
    pair = np.hstack([render(full, DPI)] * 2)
    with pytest.raises(ScanError, match="the same marker appears twice") as e:
        scan(_photo(pair, 14, size=(4000, 3000)), full)
    assert not isinstance(e.value, UncutSheet)


# the near sheet's bottom right corner is out of the photo and the far sheet's is in it
TWO_SHEETS = {"s02-myphone-lamp-f015.jpg"}


def test_marker_fit_on_corpus_frames():
    """Full-page frames get the check too (least squares: median ~0.6 mm, max 1.49 mm here, 1.84 mm on the
    half-page kit). Measured on every frame whose markers name the template, so a refusal can't hide one.
    Only a frame that mixes two sheets may be over the bound, and scan refuses it."""
    frames = CORPUS / "frames"
    if not frames.is_dir():
        pytest.skip(f"{frames} is absent (git-ignored); make it with `bubblelibre frames`")
    t = load(CORPUS / "template.json")
    fits = {}
    for p in sorted(frames.glob("*.jpg")):
        markers = detect_markers(cv2.cvtColor(cv2.imread(str(p)), cv2.COLOR_BGR2GRAY))
        try:
            assert identify_template(markers, {t.id: t}) is t
            H, used = marker_homography(t, markers)
        except ScanError:
            continue
        fits[p.name] = marker_fit_mm(t, used, H)
    over = {name for name, f in fits.items() if f > MAX_MARKER_FIT_MM}
    one = [f for name, f in fits.items() if name not in over]
    print(f"\n{len(fits)} corpus frames aligned: marker fit median {np.median(one):.3f}, p95 "
          f"{np.percentile(one, 95):.3f}, max {max(one):.3f} mm; over {MAX_MARKER_FIT_MM} mm: {sorted(over)}")
    assert over == TWO_SHEETS
    for name in over:
        with pytest.raises(MarkerFit):
            scan(cv2.imread(str(frames / name)), t)


def test_eval_reports_marker_fit_and_refusals(tmp_path):
    half = _filled(HALF, 15)
    cv2.imwrite(str(tmp_path / "half.png"), _photo(half.image, 20))
    (tmp_path / "half.json").write_text(json.dumps({"responses": half.labels}))
    page = _page(HALF, half.image)
    cv2.imwrite(str(tmp_path / "uncut.png"), _photo(page, 21))
    _paint_white(page, HALF, (2, 3), 0)
    _paint_white(page, HALF, (0, 1), HALF.height_mm)
    cv2.imwrite(str(tmp_path / "mixed.png"), _photo(page, 4))
    for name in ("uncut", "mixed"):
        (tmp_path / f"{name}.json").write_text(json.dumps({"responses": {}}))
    rep = evaluate_dir(tmp_path, {HALF.id: HALF}).to_dict()
    assert rep["silent_errors"] == 0 and rep["refusals"] == {"uncut": 1, "marker_fit": 1}
    assert 0 < rep["max_marker_fit_mm"] < 0.7


def test_cli_scan_says_cut_first(tmp_path, capsys):
    from bubblelibre.cli import main
    doc = layout_sheet({"id": 11, "name": "Half", "per_page": 2,
                        "sections": [{"type": "options", "options": 4, "count": 20}]})
    (tmp_path / "t.json").write_text(json.dumps(doc))
    cv2.imwrite(str(tmp_path / "uncut.jpg"), _photo(_page(HALF), 22))
    assert main(["scan", str(tmp_path / "t.json"), str(tmp_path / "uncut.jpg")]) == 1
    assert "Cut the sheet in half first: show one sheet at a time" in capsys.readouterr().err
