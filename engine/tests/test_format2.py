"""Template format 2 and the half-page (2 per A4) layout. See the half-page sheets spec."""

import copy
import json
from pathlib import Path

import pytest

from bubblelibre import layout
from bubblelibre.layout import LayoutError, layout_sheet
from bubblelibre.template import FORMATS, TemplateError, from_dict

FIXTURES = Path(__file__).parent.parent.parent / "app" / "test" / "fixtures"
HALF = {"id": 11, "name": "Half", "per_page": 2, "sections": [{"type": "options", "options": 4, "count": 20}]}
CHOICES = {"T/F": {"type": "true_false"}, "A to C": {"type": "options", "options": 3},
           "A to D": {"type": "options", "options": 4}, "A to E": {"type": "options", "options": 5}}
# The spec's 2-per-page capacity table: ID digits -> most questions of one answer type that fit.
CAPACITY = {4: (50, 40, 30, 30), 6: (40, 30, 30, 20), 8: (40, 30, 20, 20), 10: (30, 30, 20, 20), 12: (30, 20, 20, 10)}


def _stored_layouts():
    cases = [json.load(open(p)) for p in sorted(FIXTURES.glob("sheet_*.json"))]
    cases = [c for c in cases if "spec" in c]  # sample-quiz is a hand-made template
    return cases + json.load(open(FIXTURES / "random_layouts.json"))


@pytest.mark.parametrize("case", _stored_layouts(), ids=lambda c: str(c["spec"]["id"]))
def test_format1_layouts_unchanged(case):
    if case.get("error"):
        with pytest.raises(LayoutError):
            layout_sheet(case["spec"])
    else:
        assert layout_sheet(case["spec"]) == case["template"]


def test_engine_sheets_are_in_the_stored_layouts():
    stored = {json.dumps(c["spec"], sort_keys=True) for c in _stored_layouts()}
    for p in (Path(__file__).parent.parent / "sheets").glob("*.json"):
        spec = json.load(open(p))
        if spec.get("per_page", 1) == 1:  # the kit's half-page spec is checked by test_kit.py
            assert json.dumps(spec, sort_keys=True) in stored, p.name


def test_format1_spec_with_per_page_1_is_unchanged():
    spec = {k: v for k, v in HALF.items() if k != "per_page"}
    assert layout_sheet({**spec, "per_page": 1}) == layout_sheet(spec)
    assert layout_sheet(spec)["format"] == 1 and "print" not in layout_sheet(spec)


def test_half_page_is_format_2():
    doc = layout_sheet(HALF)
    assert doc["format"] == 2
    assert doc["page"] == {"width_mm": 210, "height_mm": 148.5}
    assert doc["print"] == {"paper": "a4", "per_page": 2}
    assert doc["bubble"]["letters"] is layout.LETTERS_IN_BUBBLES is False
    sid = doc["blocks"][0]
    assert (sid["id"], sid["x_mm"], sid["y_mm"]) == ("student_id", 30, 56)
    assert doc["name_field"] == {"x_mm": 20, "y_mm": 26, "w_mm": 170, "h_mm": 10}


def _fits(digits, section, count):
    try:
        layout_sheet({"id": 1, "per_page": 2, "student_id_digits": digits, "sections": [{**section, "count": count}]})
        return True
    except LayoutError:
        return False


def _capacity(digits, section):
    n = 1
    while _fits(digits, section, n + 1):
        n += 1
    return n


@pytest.mark.parametrize("digits", sorted(CAPACITY))
def test_half_page_capacity_table(digits):
    assert tuple(_capacity(digits, s) for s in CHOICES.values()) == CAPACITY[digits]


@pytest.mark.parametrize("digits", [4, 6, 12])
@pytest.mark.parametrize("choice", list(CHOICES))
def test_half_page_first_row_and_bottom(digits, choice):
    count = CAPACITY[digits][list(CHOICES).index(choice)]
    t = from_dict(layout_sheet({"id": 1, "per_page": 2, "student_id_digits": digits,
                                "sections": [{**CHOICES[choice], "count": count}]}))
    sid = t.question("student_id")
    id_right = sid.centers[..., 0].max() + t.bubble_d_mm / 2
    answers = [q for q in t.questions if q.id != "student_id"]
    tops = {}
    for q in answers:
        x = float(q.centers[0, 0, 0])
        tops[x] = min(tops.get(x, 999.0), float(q.centers[0, 0, 1]))
    assert set(tops.values()) == {67.0}                       # every column's first row
    assert max(float(q.centers[..., 1].max()) for q in answers) <= 122.25
    assert min(tops) == id_right + 8 + 9                       # column at ID edge + 8, then 9 mm of row numbers


@pytest.mark.parametrize("letters", [False, True, "junk"])
@pytest.mark.parametrize("per_page", [None, 1])
def test_letters_need_multi_up(per_page, letters):
    spec = {k: v for k, v in HALF.items() if k != "per_page"} | {"letters": letters}
    if per_page:
        spec["per_page"] = per_page
    with pytest.raises(LayoutError, match="letters are only on 2 or 4 per page"):
        layout_sheet(spec)


def test_multi_up_needs_a4():
    with pytest.raises(LayoutError, match="2 per page is only on A4 paper"):
        layout_sheet({**HALF, "paper": "letter"})


def test_per_page_4_not_yet():
    with pytest.raises(LayoutError, match="4 per page is not available yet"):
        layout_sheet({**HALF, "per_page": 4})


@pytest.mark.parametrize("bad", [0, 3, 8, "2", 2.0, True, None])
def test_per_page_must_be_1_2_or_4(bad):
    with pytest.raises(LayoutError, match="per_page"):
        layout_sheet({**HALF, "per_page": bad})


@pytest.mark.parametrize("letters", [None, False, True])
def test_format_2_round_trips(letters):
    spec = HALF if letters is None else {**HALF, "letters": letters}
    doc = layout_sheet(spec)
    t = from_dict(doc)
    assert (t.per_page, t.letters) == (2, bool(letters))
    assert (t.width_mm, t.height_mm) == (210, 148.5)


def test_format_1_template_is_one_per_page_without_letters():
    t = from_dict(layout_sheet({k: v for k, v in HALF.items() if k != "per_page"}))
    assert (t.per_page, t.letters) == (1, False)


def test_formats_are_1_and_2():
    assert FORMATS == (1, 2)
    doc = layout_sheet(HALF)
    for fmt in (0, 3, "2", None):  # 1.0 stays accepted as before
        with pytest.raises(TemplateError, match="format"):
            from_dict({**doc, "format": fmt})


@pytest.mark.parametrize("damage", [
    lambda d: d.pop("print"),
    lambda d: d["print"].pop("per_page"),
    lambda d: d["print"].update(per_page=1),
    lambda d: d["print"].update(per_page=3),
    lambda d: d["print"].update(paper="letter"),
    lambda d: d["bubble"].update(letters="yes"),
])
def test_bad_format_2_is_refused(damage):
    doc = copy.deepcopy(layout_sheet(HALF))
    damage(doc)
    with pytest.raises(TemplateError):
        from_dict(doc)
