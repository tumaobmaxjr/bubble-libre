"""3 of 4 corner squares decoded: the 4th is found by its known pattern (ADR-0001, 2026-12-08)."""

from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, load, scan
from bubblelibre.layout import layout_sheet
from bubblelibre.render import render, render_page
from bubblelibre.scan import PX_PER_MM, detect_markers
from bubblelibre.template import from_dict

T = load(Path(__file__).parent.parent / "templates" / "sample-quiz.json")
DPI = PX_PER_MM * 25.4


def region(img, t, corner, pad_mm=4.0):
    sq = t.marker_squares_mm()[corner]
    (x0, y0), (x1, y1) = ((sq.min(0) - pad_mm) * PX_PER_MM).astype(int), ((sq.max(0) + pad_mm) * PX_PER_MM).astype(int)
    return img[max(y0, 0):y1, max(x0, 0):x1]


@pytest.mark.parametrize("corner", range(4))
def test_a_blurred_fourth_square_is_located_and_the_sheet_read(corner):
    img = render(T, DPI)
    part = region(img, T, corner)
    part[:] = cv2.GaussianBlur(part, (0, 0), 1.3 * PX_PER_MM)
    assert len(detect_markers(img)) == 3  # or the test shows nothing
    result = scan(img, T)
    assert result.markers_found == 4 and result.marker_fit_mm < 0.5


@pytest.mark.parametrize("corner", range(4))
def test_a_covered_fourth_square_is_still_refused(corner):
    img = render(T, DPI)
    x, y = (T.marker_squares_mm()[corner].mean(0) * PX_PER_MM).astype(int)  # a fingertip over the corner
    cv2.ellipse(img, (int(x), int(y)), (int(13 * PX_PER_MM), int(10 * PX_PER_MM)), 35, 0, 360, 150, -1)
    with pytest.raises(ScanError, match="only 3 of 4"):
        scan(img, T)


def test_three_squares_across_the_copies_of_an_uncut_page_are_refused():
    sheet = Path(__file__).parent.parent / "sheets" / "half-20-abcd.json"
    t = from_dict(layout_sheet(__import__("json").loads(sheet.read_text())))
    page = render_page(t, dpi=int(DPI))
    top, bottom = page[: int(t.height_mm * PX_PER_MM)], page[int(t.height_mm * PX_PER_MM):]
    for img, corner in ((top, 2), (top, 3), (bottom, 0), (bottom, 1), (bottom, 3)):
        region(img, t, corner, pad_mm=1.0)[:] = 255
    assert len(detect_markers(page)) == 3  # two from the top copy, one from the bottom one
    with pytest.raises(ScanError):
        scan(page, t)
