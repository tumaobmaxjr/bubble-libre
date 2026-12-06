"""The sheet-wide safety checks on a sheet laid out beside the Student ID (spec 2026-12-06-sheet-100): the marker
fit, the faded print and the name crop work on its template as on any full page."""

import sys

import numpy as np
import pytest

from bubblelibre import synth
from bubblelibre.layout import layout_sheet
from bubblelibre.render import render
from bubblelibre.scan import MarkerFit, crop_name, scan
from bubblelibre.template import from_dict

DPI = 200
PHOTO = (2000, 2700)


@pytest.fixture(scope="module", params=[6, 12])
def t(request):
    t = from_dict(layout_sheet({"id": 21, "student_id_digits": request.param,
                                "sections": [{"type": "options", "options": 4, "count": 100}]}))
    assert any(q.centers[..., 1].min() < 124 for q in t.questions if q.id != "student_id")  # beside the ID
    return t


def _photo(img, seed):
    return synth.photograph(img, np.random.default_rng(seed), size=PHOTO, rotate180=False)


def test_one_bad_marker_corner_is_refused(t, monkeypatch):
    filled = synth.fill(t, np.random.default_rng(1), dpi=DPI)
    photo = _photo(filled.image, 2)
    res = scan(photo, t)
    assert res.responses == filled.labels and res.marker_fit_mm < 0.7
    mod = sys.modules["bubblelibre.scan"]
    real = mod.detect_markers

    def one_corner_off(gray):  # as test_uncut: one marker corner 5 mm off
        markers = [(m, p.copy()) for m, p in real(gray)]
        p = markers[0][1]
        p[2] += (p[2] - p[0]) / np.linalg.norm(p[2] - p[0]) * 5 * np.linalg.norm(p[1] - p[0]) / 12.0
        return markers
    monkeypatch.setattr(mod, "detect_markers", one_corner_off)
    with pytest.raises(MarkerFit):
        scan(photo, t)


def test_washed_out_print_flags_every_blank_faded(t):
    filled = synth.fill(t, np.random.default_rng(3), dpi=DPI)
    washed = (255 - (255 - filled.image.astype(np.float32)) * 0.45).astype(np.uint8)  # a pale photocopy
    res = scan(_photo(washed, 4), t)
    blanks = [q for q, v in filled.labels.items() if v is None or (isinstance(v, str) and not v.strip("?"))]
    assert blanks  # the fill leaves some questions blank
    faded = {f.question_id for f in res.flags if f.reason == "faded"}
    assert set(blanks) <= faded
    silent = [q for q, v in filled.labels.items() if q not in res.flagged() and res.responses[q] != v]
    assert silent == []


def test_crop_name_returns_the_written_name(t):
    ppm = DPI / 25.4
    img = render(t, DPI)
    b = t.name_box
    img[int((b.y + 3) * ppm):int((b.y + 7) * ppm), int((b.x + 30) * ppm):int((b.x + 100) * ppm)] = 0
    crop = crop_name(scan(_photo(img, 5), t, keep_aligned=True), t)
    blank = crop_name(scan(_photo(render(t, DPI), 5), t, keep_aligned=True), t)
    assert crop.shape == blank.shape == (round(b.h * 8), round(b.w * 8))
    assert crop.mean() < blank.mean() - 15
