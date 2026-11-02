import numpy as np
import pytest

from bubblelibre import ScanError, TemplateError, scan
from bubblelibre.render import render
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
    res = scan(shoot(img), {1: t1, 300: t300})
    assert res.template_id == 300
    assert res.markers_found == (4 if covered is None else 3)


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
