from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, TemplateError, scan
from bubblelibre.render import render
from bubblelibre.scan import detect_markers, identify_template
from bubblelibre.synth import photograph
from bubblelibre.template import decode_marker, from_dict

DPI = 200
PHOTO = (2000, 2700)


def quiz(tid):
    return from_dict({"format": 1, "id": tid, "blocks": [
        {"type": "options", "options": 4, "first": 1, "count": 3, "x_mm": 40, "y_mm": 60}]})


def shoot(img, seed=0):
    return photograph(img, np.random.default_rng(seed), size=PHOTO)


def cover(img, t, corner):
    ppm = DPI / 25.4
    sq = t.marker_squares_mm()[corner]
    (x0, y0), (x1, y1) = (sq.min(0) * ppm).astype(int) - 2, (sq.max(0) * ppm).astype(int) + 2
    img[y0:y1, x0:x1] = 255


def test_marker_ids_split_template_id_across_pairs():
    t = from_dict({"format": 1, "id": 1234, "blocks": []})
    assert t.marker_ids() == {0: 4, 1: 254, 2: 734, 3: 984}   # 1234 = 4*250 + 234
    assert [decode_marker(m) for m in t.marker_ids().values()] == [(0, 4), (1, 4), (2, 234), (3, 234)]


def test_max_template_id_is_62499():
    from_dict({"format": 1, "id": 62499, "blocks": []})
    with pytest.raises(TemplateError, match="id"):
        from_dict({"format": 1, "id": 62500, "blocks": []})


@pytest.mark.parametrize("covered", [None, 0, 1, 2, 3])
def test_any_three_markers_identify_the_template(covered):
    # template id 300 (pair values 1 and 50) next to template id 1 (pair values 0 and 1)
    t1, t300 = quiz(1), quiz(300)
    img = render(t300, DPI)
    if covered is not None:
        cover(img, t300, covered)
    photo = cv2.cvtColor(shoot(img), cv2.COLOR_BGR2GRAY)
    assert identify_template(detect_markers(photo), {1: t1, 300: t300}).id == 300
    if covered is None:
        assert scan(photo, {1: t1, 300: t300}).markers_found == 4
    else:  # identified, but 3 markers can't align it reliably: retake
        with pytest.raises(ScanError, match="all four corner squares"):
            scan(photo, {1: t1, 300: t300})


def test_markers_from_two_templates_raise():
    # paste the bottom half of a template-2 sheet under the top half of a template-300 sheet
    t2, t300 = quiz(2), quiz(300)
    img = render(t300, DPI)
    h = img.shape[0] // 2
    img[h:] = render(t2, DPI)[h:]
    with pytest.raises(ScanError, match="disagree"):
        scan(shoot(img), {2: t2, 300: t300})


def test_one_pair_with_two_values_raises():
    # left half of template 300 beside the right half of template 2: the top pair carries 1 and 0
    t2, t300 = quiz(2), quiz(300)
    img = render(t300, DPI)
    w = img.shape[1] // 2
    img[:, w:] = render(t2, DPI)[:, w:]
    with pytest.raises(ScanError, match="disagree"):
        scan(shoot(img), {2: t2, 300: t300})


def test_two_stacked_sheets_sharing_top_markers_raise():
    """Ready-made sheets 1001 and 1002 print the same top markers; a photo showing both must not be read."""
    import json
    from pathlib import Path
    from bubblelibre.layout import layout_sheet
    from bubblelibre.synth import draw_mark
    sheets = Path(__file__).parent.parent / "sheets"
    tA = from_dict(layout_sheet(json.load(open(sheets / "20-abcd.json"))))
    tB = from_dict(layout_sheet(json.load(open(sheets / "50-abcd.json"))))
    A, B = render(tA, DPI), render(tB, DPI)
    rng = np.random.default_rng(0)
    for q in ("q1", "q2", "q3"):
        draw_mark(A, tA.question(q).centers[0, 1], tA, DPI, "pencil", rng)
    h, w = A.shape
    canvas = np.full((h + 300, w), 255, np.uint8)
    canvas[:h], canvas[300:] = B, A  # sheet A lies on sheet B, B's top edge still showing
    with pytest.raises(ScanError, match="two sheets"):
        scan(photograph(canvas, np.random.default_rng(0), size=(2200, 3300)), {tA.id: tA, tB.id: tB})


def test_a_square_two_pixels_a_cell_decodes_on_a_shaded_preview_frame():
    # OpenCV's default of 4 sampled pixels per cell finds only 3 of the 4 on this frame
    png = Path(__file__).parents[2] / "app/test/fixtures/gate/s04-myphone-shadow-f039.png"
    assert len(detect_markers(cv2.imread(str(png), cv2.IMREAD_GRAYSCALE))) == 4
