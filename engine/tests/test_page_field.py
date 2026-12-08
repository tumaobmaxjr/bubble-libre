"""The page field (ADR-0005, 2026-12-08): where each printed bubble really is on a curled page."""

import copy
import json
from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import ScanError, load, scan
from bubblelibre.render import render
from bubblelibre.scan import PX_PER_MM
from bubblelibre.synth import Distortion, bend_sheet
from bubblelibre.template import from_dict

T = load(Path(__file__).parent.parent / "templates" / "sample-quiz.json")
ID = "123457"
DPI = PX_PER_MM * 25.4  # a render at the aligned sheet's own scale


def moved(qid="student_id", row=None, col=None, dx=0.0, dy=0.0):
    t = copy.deepcopy(T)
    c = t.question(qid).centers
    (c[row] if row is not None else c[:, col] if col is not None else c)[...] += (dx, dy)
    return t


def sheet(t):
    img = render(t, DPI)
    centers = t.question("student_id").centers
    marks = [centers[int(d), col] for col, d in enumerate(ID)] + [t.question("q1").centers[0, 1]]
    for x, y in marks * 1:
        cv2.circle(img, (round(x * PX_PER_MM), round(y * PX_PER_MM)), round(t.bubble_d_mm / 2 * PX_PER_MM), 20, -1)
    return img


def check(result):
    flagged = result.flagged()
    assert result.responses["student_id"] == ID or "student_id" in flagged
    assert result.responses["q1"] == "B" or "q1" in flagged


@pytest.mark.parametrize("axis", ["x", "y"])
@pytest.mark.parametrize("sign", [1.0, -1.0])
def test_a_page_bowed_5_mm_is_read(axis, sign):
    lit = sheet(T)  # lit unevenly, like a photo: a pure white curled render is refused as clipped
    lit = (lit * np.linspace(0.8, 0.97, lit.shape[1])).astype(np.uint8)
    bent = bend_sheet(lit, Distortion(curl_mm=5.0, curl_axis=axis, curl_sign=sign), round(DPI))
    result = scan(bent, T)
    assert result.responses["student_id"] == ID and result.responses["q1"] == "B"
    assert not {"student_id", "q1"} & result.flagged()


def test_a_question_printed_off_the_page_field_is_flagged():
    result = scan(sheet(moved("q7", dy=1.5)), T)
    assert "q7" in result.flagged()


def test_a_flat_page_reads_with_nothing_off_the_field():
    result = scan(sheet(T), T)
    assert result.responses["student_id"] == ID
    assert not {"student_id", "q1", "q7"} & {f.question_id for f in result.flags if f.reason == "ambiguous"}


@pytest.mark.parametrize("where", [dict(row=3, dy=0.7), dict(col=2, dx=0.7), dict(dx=0.5, dy=0.5),
                                   dict(row=3, dy=3.0), dict(row=3, dy=-3.0), dict(col=2, dx=3.0)])
def test_a_code_grid_off_its_place_is_never_silently_another_id(where):
    try:
        result = scan(sheet(moved(**where)), T)
    except ScanError:
        return
    check(result)


def test_a_template_with_one_question_does_not_crash():
    t = from_dict({"format": 1, "id": 7, "blocks": [
        {"type": "options", "x_mm": 60, "y_mm": 100, "options": 4, "first": 1, "count": 1}]})
    assert scan(render(t, DPI), t).responses == {"q1": None}


def test_a_loop_drawn_wide_of_the_outline_is_flagged():
    img = render(T, DPI)
    x, y = T.question("q1").centers[0, 0] * PX_PER_MM
    cv2.circle(img, (round(x), round(y)), round(3.55 * PX_PER_MM), 90, round(0.4 * PX_PER_MM), cv2.LINE_AA)
    assert "q1" in scan(img, T).flagged()


def test_a_curled_overexposed_photo_is_not_taken_for_a_clean_scan():
    """x2 exposure washes marks to paper while the outlines stay black; sampled at their fitted places the outlines
    look like a clean scan's, and 6 answered questions read as sure blanks (2026-12-08)."""
    fixtures = Path(__file__).parents[2] / "app" / "test" / "fixtures"
    t = from_dict(json.loads((fixtures / "sheet_half-20abcd.json").read_text())["template"])
    stem = fixtures / "photos" / "synth-1-187-half-20abcd-glare-x2"
    labels = json.loads(stem.with_suffix(".json").read_text())["label"]["responses"]
    try:
        result = scan(cv2.imread(f"{stem}.jpg"), t)
    except ScanError:
        return
    assert [q for q, want in labels.items() if q not in result.flagged() and result.responses[q] != want] == []
