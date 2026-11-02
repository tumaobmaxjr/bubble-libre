from pathlib import Path

import numpy as np
import pytest

from bubblelibre import TemplateError, load, scan
from bubblelibre.render import render
from bubblelibre.scan import crop_name
from bubblelibre.synth import photograph
from bubblelibre.template import from_dict

TEMPLATES = Path(__file__).parent.parent / "templates"
DPI = 200
PHOTO = (2000, 2700)


@pytest.fixture(scope="module")
def t():
    return load(TEMPLATES / "sample-quiz.json")


def shoot(img, seed=0):
    return photograph(img, np.random.default_rng(seed), size=PHOTO)


def test_name_field_loads_and_renders(t):
    assert (t.name_box.x, t.name_box.y, t.name_box.w, t.name_box.h) == (20, 28, 120, 10)
    ppm = DPI / 25.4
    img = render(t, DPI)
    b = t.name_box
    inside = img[int(b.y * ppm):int((b.y + b.h) * ppm) + 2, int(b.x * ppm):int((b.x + b.w) * ppm)]
    assert inside.min() < 100                          # "Name:" and the writing line are printed


def test_crop_name_returns_the_written_name(t):
    ppm = DPI / 25.4
    img = render(t, DPI)
    b = t.name_box
    img[int((b.y + 3) * ppm):int((b.y + 7) * ppm), int((b.x + 30) * ppm):int((b.x + 100) * ppm)] = 0
    crop = crop_name(scan(shoot(img), t, keep_aligned=True), t)
    assert crop.shape == (80, 960)                     # 10 mm x 120 mm at 8 px/mm
    assert crop.mean() < 235                           # the ink is in the crop
    blank = crop_name(scan(shoot(render(t, DPI)), t, keep_aligned=True), t)
    # synthetic lighting greys the paper, so the plan's absolute check alone passes on a blank crop too
    assert crop.mean() < blank.mean() - 15


def test_crop_name_none_without_field():
    t = from_dict({"format": 1, "id": 5, "blocks": [
        {"type": "options", "options": 4, "first": 1, "count": 2, "x_mm": 40, "y_mm": 60}]})
    assert crop_name(scan(shoot(render(t, DPI)), t, keep_aligned=True), t) is None


def test_crop_name_needs_the_aligned_sheet(t):
    with pytest.raises(ValueError, match="keep_aligned"):
        crop_name(scan(shoot(render(t, DPI)), t), t)


def test_bubble_inside_name_field_rejected():
    with pytest.raises(TemplateError, match="name field"):
        from_dict({"format": 1, "id": 6, "name_field": {"x_mm": 30, "y_mm": 60, "w_mm": 50, "h_mm": 10},
                   "blocks": [{"type": "options", "options": 4, "first": 1, "count": 1,
                               "x_mm": 40, "y_mm": 65}]})
