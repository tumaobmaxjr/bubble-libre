"""Cut sheets (format 2): render, A4 pages with cut lines, letters in bubbles, synthetic photos."""

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, scan
from bubblelibre import render as rendering
from bubblelibre.layout import layout_sheet
from bubblelibre.render import render, render_page
from bubblelibre.scan import detect_markers
from bubblelibre.synth import fill, photograph
from bubblelibre.template import from_dict

SPEC = {"id": 11, "name": "Half", "per_page": 2, "sections": [{"type": "options", "options": 4, "count": 20}]}
DPI = 200
PHOTO = (2000, 1500)


def half(**over):
    return from_dict(layout_sheet({**SPEC, **over}))


def silent_errors(res, labels):
    """Questions read with a value that differs from the label and are not flagged."""
    return [q for q, v in labels.items() if res.responses[q] != v and q not in res.flagged()]


def read_or_refuse(photo, t, labels):
    """True if the photo read (every unflagged answer correct), False if refused; a wrong read fails."""
    try:
        res = scan(photo, t)
    except ScanError:
        return False
    assert silent_errors(res, labels) == []
    assert res.markers_found == 4
    return True


@pytest.mark.parametrize("realism, at_least", [("basic", 10), ("hard", 5)])
def test_half_sheet_scans_back(realism, at_least):
    t = half()
    reads = 0
    for seed in range(10):
        rng = np.random.default_rng(seed)
        filled = fill(t, rng, dpi=DPI)
        reads += read_or_refuse(photograph(filled.image, rng, size=PHOTO, realism=realism, dpi=DPI), t, filled.labels)
    assert reads >= at_least


@pytest.mark.parametrize("dpi", [100, 200, 300])
def test_render_page_has_two_copies_and_a_cut_line(dpi):
    t = half()
    page = render_page(t, dpi)
    assert page.shape == (round(297 * dpi / 25.4), round(210 * dpi / 25.4))
    found = detect_markers(page)
    ids = sorted(i for i, _ in found)
    assert len(ids) == 8 and ids == sorted(list(t.marker_ids().values()) * 2)


@pytest.mark.parametrize("dpi", [100, 200, 300])
def test_cut_line_never_adds_a_marker(dpi):
    page = render_page(half(), dpi)
    assert len(detect_markers(page)) == 8
    # and the line is really there: dashes of grey along the cut
    y = round(148.5 * dpi / 25.4)
    assert (page[y - 3 : y + 4, round(30 * dpi / 25.4) : round(180 * dpi / 25.4)] < 200).any()


def test_letters_variant_scans_back_blank_and_filled():
    t = half(letters=True)
    assert t.letters
    rng = np.random.default_rng(3)
    blank = scan(photograph(render(t, DPI), rng, size=PHOTO, rotate180=False), t)
    assert all(v is None for k, v in blank.responses.items() if k != "student_id")
    assert [(f.question_id, f.reason) for f in blank.flags] == [("student_id", "blank")]
    filled = fill(t, rng, dpi=DPI)
    res = scan(photograph(filled.image, rng, size=PHOTO), t)
    assert silent_errors(res, filled.labels) == []
    assert sum(res.responses[q] == v for q, v in filled.labels.items()) >= len(filled.labels) - 3


def test_letters_change_the_sheet_and_drop_column_headers():
    plain, lettered = render(half(), 300), render(half(letters=True), 300)
    t = half(letters=True)
    cx, cy = (int(round(v * 300 / 25.4)) for v in t.question("q1").centers[0, 0])
    r = int(1.0 * 300 / 25.4)
    inner = lambda im: im[cy - r : cy + r, cx - r : cx + r]  # noqa: E731
    assert (inner(plain) == 255).all() and (inner(lettered) < 255).any()
    # grey, not black
    assert inner(lettered).min() >= 255 * (1 - rendering.LETTER_DARKNESS) - 40
    # no header row above the first question's columns
    hy = int(round((t.question("q1").centers[0, 0, 1] - 6.0 * 0.85) * 300 / 25.4))
    assert (lettered[hy - 8 : hy + 8, cx - 20 : cx + 20] == 255).all()


def test_sloppy_cut_on_dark_desk_reads_or_refuses():
    """Both halves of a printed page (cut line, "Cut here" and all), each cut 5 mm into the other half and
    5 mm short of the line, on a dark desk: a photo reads right or is refused, and at least 85% must read."""
    t = half()
    dpi = 200
    ppm = dpi / 25.4
    cut = round(148.5 * ppm)
    reads = total = 0
    for seed in range(20):
        rng = np.random.default_rng(seed)
        top, bottom = fill(t, rng, dpi=dpi), fill(t, rng, dpi=dpi)
        page = render_page(t, dpi)
        for img, y0 in ((top.image, 0), (bottom.image, cut)):  # min keeps the cut-line ink
            region = page[y0 : y0 + img.shape[0]]
            region[:] = np.minimum(region, img[: region.shape[0]])
        for half_, labels in (("top", top.labels), ("bottom", bottom.labels)):
            for off_mm in (5, -5):
                y = cut + round(off_mm * ppm)
                sheet = page[:y] if half_ == "top" else page[y:]
                pad = 60
                canvas = np.full((sheet.shape[0] + 2 * pad, sheet.shape[1] + 2 * pad), 40, np.uint8)
                canvas[pad:-pad, pad:-pad] = sheet
                photo = photograph(canvas, rng, size=PHOTO, realism="hard", dpi=dpi, shadow=False)
                total += 1
                reads += read_or_refuse(photo, t, labels)
    # 79/80 read before clipped-glare flags (ADR-0005); the 9 more refused all have a blown glare spot
    assert reads >= 0.85 * total, (reads, total)


def test_four_per_page_render_has_four_copies_and_both_cut_lines():
    # layout refuses 4 per page until Task 11: build the quarter template by hand from a half
    doc = layout_sheet(SPEC)
    sid = doc["blocks"][0]
    doc.update(page={"width_mm": 105, "height_mm": 148.5}, print={"paper": "a4", "per_page": 4},
               name_field={**doc["name_field"], "w_mm": 75}, blocks=[{**sid, "x_mm": 19}])
    t = from_dict(doc)
    dpi = 200
    page = render_page(t, dpi)
    ids = sorted(i for i, _ in detect_markers(page))
    assert ids == sorted(list(t.marker_ids().values()) * 4)
    ppm = dpi / 25.4
    px = lambda v: round(v * ppm)  # noqa: E731
    x, y = px(105), px(148.5)
    col = page[:, x - 1 : x + 2].min(axis=1)
    assert (col[: y - px(3)] < 200).any() and (col[y + px(3) :] < 200).any()  # the vertical cut is drawn
    assert (col[y - px(2) : y - px(1.2)] >= 200).all()  # but not through the label box
    assert (page[y - px(1) : y + px(1), x - px(8) : x + px(8)] < 200).any()  # and the label is there


@pytest.mark.parametrize("seed", range(3))
def test_upside_down_half_reads(seed):
    t = half()
    rng = np.random.default_rng(seed)
    filled = fill(t, rng, dpi=DPI)
    res = scan(photograph(filled.image, rng, size=PHOTO, rotate180=True), t)
    assert silent_errors(res, filled.labels) == []
    assert sum(res.responses[q] == v for q, v in filled.labels.items()) >= len(filled.labels) - 3
