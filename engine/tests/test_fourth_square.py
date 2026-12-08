"""3 of 4 corner squares decoded: the 4th is found by its known pattern (ADR-0001, 2026-12-08)."""

from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, load, scan
from bubblelibre.layout import layout_sheet
from bubblelibre.render import aruco_dictionary, render, render_page
from bubblelibre.scan import (LOCATE_MIN_BITS_MARGIN, LOCATE_MIN_BITS_NCC, PX_PER_MM, bits_scores, detect_markers,
                              locate_fourth)
from bubblelibre.template import from_dict

T = load(Path(__file__).parent.parent / "templates" / "sample-quiz.json")
DPI = PX_PER_MM * 25.4


def region(img, t, corner, pad_mm=4.0):
    sq = t.marker_squares_mm()[corner]
    (x0, y0), (x1, y1) = ((sq.min(0) - pad_mm) * PX_PER_MM).astype(int), ((sq.max(0) + pad_mm) * PX_PER_MM).astype(int)
    return img[max(y0, 0):y1, max(x0, 0):x1]


def blurred(corner: int, sigma_mm: float) -> np.ndarray:
    img = render(T, DPI)
    part = region(img, T, corner)
    part[:] = cv2.GaussianBlur(part, (0, 0), sigma_mm * PX_PER_MM)
    assert len(detect_markers(img)) == 3  # or the test shows nothing
    return img


# corners 2 and 3 are refused at the blur that stops their decoding (bits margin 0.149 and 0.137): safe
@pytest.mark.parametrize("corner,sigma_mm", [(0, 1.0), (1, 1.0)])
def test_a_blurred_fourth_square_is_located_and_the_sheet_read(corner, sigma_mm):
    result = scan(blurred(corner, sigma_mm), T)
    assert result.markers_found == 4 and result.marker_fit_mm < 0.5


def test_a_square_blurred_past_telling_its_bits_is_refused():
    with pytest.raises(ScanError, match="only 3 of 4"):
        scan(blurred(0, 1.3), T)


def test_a_square_that_could_as_well_be_another_id_is_not_located():
    side, cell = round(T.marker_size_mm * PX_PER_MM), round(T.marker_size_mm * PX_PER_MM / 7)
    own = T.marker_ids()[2]

    def square(mid):
        return cv2.aruco.generateImageMarker(aruco_dictionary(), mid, side)

    def bits(mid):
        return square(mid)[cell:-cell, cell:-cell].astype(float).ravel()

    near = max((i for i in range(1000) if i != own), key=lambda i: np.corrcoef(bits(own), bits(i))[0, 1])
    img = render(T, DPI)
    x, y = (T.marker_squares_mm()[2].min(0) * PX_PER_MM).round().astype(int)
    mix = cv2.addWeighted(square(own), 0.58, square(near), 0.42, 0)
    img[y:y + side, x:x + side] = cv2.GaussianBlur(mix, (0, 0), 0.8 * PX_PER_MM)
    markers = detect_markers(img)
    assert len(markers) == 3
    seen = cv2.GaussianBlur(img[y:y + side, x:x + side], (0, 0), 0.01)[cell:-cell, cell:-cell]
    mine, other = bits_scores(seen, own, side, PX_PER_MM)
    assert mine >= LOCATE_MIN_BITS_NCC and mine - other < LOCATE_MIN_BITS_MARGIN  # only the margin refuses it
    assert len(locate_fourth(img, markers, {T.id: T})) == 3


@pytest.mark.parametrize("corner", range(4))
def test_a_covered_fourth_square_is_still_refused(corner):
    img = render(T, DPI)
    x, y = (T.marker_squares_mm()[corner].mean(0) * PX_PER_MM).astype(int)  # a fingertip over the corner
    cv2.ellipse(img, (int(x), int(y)), (int(13 * PX_PER_MM), int(10 * PX_PER_MM)), 35, 0, 360, 150, -1)
    with pytest.raises(ScanError, match="only 3 of 4"):
        scan(img, T)


def decoy(kind: str) -> np.ndarray:
    side = round(T.marker_size_mm * PX_PER_MM)
    if kind == "other-id":  # another template's square, too blurred to decode
        marker = cv2.aruco.generateImageMarker(aruco_dictionary(), T.marker_ids()[2] + 7, side)
        return cv2.GaussianBlur(marker, (0, 0), 1.0 * PX_PER_MM)
    patch = np.full((side, side), 25, np.uint8)
    if kind == "box":  # a printed box: 1.7 mm frame
        k = round(1.7 * PX_PER_MM)
        patch[k:-k, k:-k] = 250
    return patch


@pytest.mark.parametrize("kind", ["black", "box", "other-id"])
@pytest.mark.parametrize("off_mm", [(0, 0), (-8, 0), (0, -8)])
def test_a_dark_square_that_is_not_its_pattern_is_not_located(kind, off_mm):
    img = render(T, DPI)
    region(img, T, 2, pad_mm=2.0)[:] = 250
    patch = decoy(kind)
    x, y = ((T.marker_squares_mm()[2].min(0) + off_mm) * PX_PER_MM).astype(int)
    img[y:y + len(patch), x:x + len(patch)] = patch
    markers = detect_markers(img)
    assert len(markers) == 3
    assert len(locate_fourth(img, markers, {T.id: T})) == 3
    with pytest.raises(ScanError, match="only 3 of 4"):
        scan(img, T)


def test_three_squares_across_the_copies_of_an_uncut_page_are_refused():
    sheet = Path(__file__).parent.parent / "sheets" / "half-20-abcd.json"
    t = from_dict(layout_sheet(__import__("json").loads(sheet.read_text())))
    page = render_page(t, dpi=int(DPI))
    top, bottom = page[: int(t.height_mm * PX_PER_MM)], page[int(t.height_mm * PX_PER_MM):]
    for img, corner in ((top, 2), (top, 3), (bottom, 0), (bottom, 1)):
        region(img, t, corner, pad_mm=1.0)[:] = 255
    part = region(bottom, t, 3, pad_mm=3.0)  # same pattern as the missing one, only blurred: the 4 span both copies
    part[:] = cv2.GaussianBlur(part, (0, 0), 1.2 * PX_PER_MM)
    assert len(detect_markers(page)) == 3  # two from the top copy, one from the bottom one
    with pytest.raises(ScanError):
        scan(page, t)
