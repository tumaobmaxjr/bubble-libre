"""fit_grids on its own: a code grid whose printed rows or columns sit off the template (a curled page)."""

import copy
from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, load, scan
from bubblelibre.render import render
from bubblelibre.scan import PX_PER_MM, darkness_map, fit_grids

T = load(Path(__file__).parent.parent / "templates" / "sample-quiz.json")
ID = "123457"
DPI = PX_PER_MM * 25.4  # a render at the aligned sheet's own scale


def moved(row=None, col=None, dx=0.0, dy=0.0):
    t = copy.deepcopy(T)
    c = t.question("student_id").centers
    (c[row] if row is not None else c[:, col] if col is not None else c)[...] += (dx, dy)
    return t


def sheet(t):
    img = render(t, DPI)
    centers = t.question("student_id").centers
    for col, digit in enumerate(ID):
        x, y = centers[int(digit), col] * PX_PER_MM
        cv2.circle(img, (round(x), round(y)), round(t.bubble_d_mm / 2 * PX_PER_MM), 20, -1)
    return img


def off_mm(printed):
    """How far fit_grids, given no grid shift, leaves each ID cell from where it is printed."""
    dark = darkness_map(sheet(printed), T.bubble_d_mm)
    fitted = fit_grids(dark, T, {q.id: (0.0, 0.0) for q in T.questions})
    return np.abs(fitted.question("student_id").centers - printed.question("student_id").centers).max()


@pytest.mark.parametrize("where", [dict(row=3, dy=0.7), dict(col=2, dx=0.7)])
def test_a_line_moved_0_7_mm_is_followed_and_read(where):
    printed = moved(**where)
    assert off_mm(printed) <= 0.2
    result = scan(sheet(printed), T)
    assert result.responses["student_id"] == ID
    assert "student_id" not in {f.question_id for f in result.flags}


@pytest.mark.parametrize("where", [dict(row=3, dy=3.0), dict(row=3, dy=-3.0), dict(col=2, dx=3.0)])
def test_a_line_moved_half_a_pitch_is_never_silently_another_id(where):
    try:
        result = scan(sheet(moved(**where)), T)
    except ScanError:
        return
    assert result.responses["student_id"] == ID or "student_id" in {f.question_id for f in result.flags}


def test_a_residual_of_the_whole_grid_is_not_counted_twice():
    assert off_mm(moved(dy=0.5)) <= 0.2
    assert off_mm(moved(dx=0.5, dy=0.5)) <= 0.2
