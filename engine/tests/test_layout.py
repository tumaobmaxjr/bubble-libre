import hashlib
import json
from pathlib import Path

import numpy as np
import pytest

from bubblelibre import scan
from bubblelibre.cli import main
from bubblelibre.layout import LayoutError, layout_sheet
from bubblelibre.render import render
from bubblelibre.synth import fill, photograph
from bubblelibre.template import TemplateError, from_dict, load

SHEETS = Path(__file__).parent.parent / "sheets"
DPI = 200
PHOTO = (2000, 2700)

SPEC = {"id": 7, "name": "Math Quiz 3", "paper": "a4", "student_id_digits": 6,
        "sections": [
            {"type": "options", "options": 4, "count": 20},
            {"type": "true_false", "count": 10},
            {"type": "multi_select", "options": 5, "count": 5},
            {"type": "ordinal_scale", "min": 1, "max": 5, "count": 3},
            {"type": "numerical", "digits": 3},
            {"type": "matrix", "rows": ["Clear", "Fair"], "columns": [1, 2, 3, 4, 5]},
            {"type": "ranking", "items": ["Reading", "Math", "Science"]}]}


@pytest.mark.parametrize("sheet", ["20-abcd", "50-abcd", "10tf-20abcd", "100-abcd", "100-abcd-12d"])
def test_ready_made_sheets_lay_out(sheet):
    spec = json.load(open(SHEETS / f"{sheet}.json"))
    t = from_dict(layout_sheet(spec))
    assert t.question("student_id").shape == (10, spec.get("student_id_digits", 6))
    assert t.name_box is not None


def test_numbering_runs_across_sections():
    t = from_dict(layout_sheet(SPEC))
    ids = [q.id for q in t.questions if q.id != "student_id"]
    assert ids == [f"q{n}" for n in range(1, 42)]      # 20+10+5+3 = 38, then 39, 40, 41
    assert [t.question(q).answer_type for q in ("q38", "q39", "q40", "q41")] == \
        ["ordinal_scale", "numerical", "matrix", "ranking"]


def test_student_id_digits_bounds():
    assert from_dict(layout_sheet({**SPEC, "student_id_digits": 12})).question("student_id").shape == (10, 12)
    assert from_dict(layout_sheet({**SPEC, "student_id_digits": 4})).question("student_id").shape == (10, 4)
    for bad in (3, 13):
        with pytest.raises(LayoutError, match="student_id_digits"):
            layout_sheet({**SPEC, "student_id_digits": bad})


def test_defaults_are_a4_and_six_digits():
    t = from_dict(layout_sheet({"id": 8, "sections": [{"type": "true_false", "count": 3}]}))
    assert (t.width_mm, t.height_mm) == (210, 297)
    assert t.question("student_id").shape == (10, 6)


@pytest.mark.parametrize("paper,w,h", [("a4", 210, 297), ("letter", 215.9, 279.4)])
def test_paper_fits_inside_page(paper, w, h):
    t = from_dict(layout_sheet({**SPEC, "paper": paper}))
    assert (t.width_mm, t.height_mm) == (w, h)
    assert (t.name_box.x, t.name_box.y, t.name_box.w, t.name_box.h) == (20, 26, w - 40, 10)
    pts = t.all_centers()
    assert pts[:, 0].max() < w - 20 and pts[:, 1].max() < h - 24


def test_long_section_splits_across_columns():
    t = from_dict(layout_sheet({"id": 9, "sections": [{"type": "options", "options": 4, "count": 50}]}))
    xs = {float(t.question(f"q{n}").centers[0, 0, 0]) for n in range(1, 51)}
    assert len(xs) > 1                                 # more than one column
    titles = [x for x in t.texts if x.text == "Choose one"]
    assert len(titles) == 1                            # title only above the first chunk
    headers = [x for x in t.texts if x.text == "A"]
    assert len(headers) == len(xs)                     # every chunk repeats its column headers


def test_too_many_questions_raises_layout_error():
    with pytest.raises(LayoutError, match="section 0"):
        layout_sheet({"id": 9, "sections": [{"type": "options", "options": 6, "count": 400}]})


def test_unsplittable_section_too_tall_raises_layout_error():
    with pytest.raises(LayoutError, match=r"section 1 \(ranking\)"):
        layout_sheet({"id": 9, "sections": [{"type": "true_false", "count": 1},
                                            {"type": "ranking", "items": [str(i) for i in range(40)]}]})


@pytest.mark.parametrize("spec,msg", [
    ({"id": 9, "paper": "a3", "sections": []}, "paper"),
    ({"id": 9, "sections": [{"type": "essay"}]}, r"section 0 \(essay\)"),
    ({"id": 9, "sections": [{"type": "options", "count": 2}]}, r"section 0 \(options\)"),
    ({"id": 9, "sections": [{"type": "options", "options": 4, "count": 0}]}, r"section 0 \(options\)"),
])
def test_bad_specs_raise_layout_error(spec, msg):
    with pytest.raises(LayoutError, match=msg):
        layout_sheet(spec)


def test_layout_error_is_a_template_error():
    assert issubclass(LayoutError, TemplateError)


AD = {"type": "options", "options": 4}
SPEC_100 = {"id": 9, "student_id_digits": 6, "sections": [{**AD, "count": 100}]}


@pytest.mark.parametrize("seed,spec", [(1, SPEC), (2, SPEC), (1, SPEC_100), (2, {**SPEC_100, "student_id_digits": 12})])
def test_laid_out_sheet_scans_back(seed, spec):
    t = from_dict(layout_sheet(spec))
    rng = np.random.default_rng(seed)
    filled = fill(t, rng, dpi=DPI)
    res = scan(photograph(filled.image, rng, size=PHOTO), t)
    flagged = res.flagged()
    for qid, want in filled.labels.items():
        if qid in flagged:  # only a blank required field may be flagged
            assert qid == "student_id" and want == ""
        else:
            assert res.responses[qid] == want, qid


def test_cli_layout_writes_a_loadable_template(tmp_path):
    out = tmp_path / "t.json"
    assert main(["layout", str(SHEETS / "50-abcd.json"), str(out)]) == 0
    t = load(out)
    assert t.id == 1002 and len([q for q in t.questions if q.id != "student_id"]) == 50


@pytest.mark.parametrize("spec", [{"sections": []}, {"id": 70000, "sections": []}, {"id": "7", "sections": []}])
def test_bad_template_id_raises_layout_error(spec):
    with pytest.raises(LayoutError, match="id"):
        layout_sheet(spec)


@pytest.mark.parametrize("text", ['{"sections": []}', '{bad json', '{"id": 70000, "sections": []}'])
def test_layout_cli_reports_bad_specs_without_traceback(tmp_path, capsys, text):
    spec = tmp_path / "spec.json"
    spec.write_text(text)
    assert main(["layout", str(spec), str(tmp_path / "out.json")]) == 1
    assert "spec.json" in capsys.readouterr().err


def test_text_widths_do_not_depend_on_opencv(monkeypatch):
    import cv2

    from bubblelibre import layout

    def no_cv2(*a, **k):
        raise AssertionError("layout must not measure text with cv2")
    monkeypatch.setattr(cv2, "getTextSize", no_cv2)
    from_dict(layout_sheet(SPEC))
    widths = layout.TEXT_WIDTHS["3.0"]
    assert layout._text_mm("Ab", 3.0) == widths["A"] + widths["b"]
    # a character missing from the table counts as the widest one: columns only grow
    assert layout._text_mm("é", 3.0) == max(widths.values())


@pytest.mark.parametrize("digits", [4, 6, 8, 10, 12])
def test_100_a_to_d_fit_on_a4_beside_the_id(digits):
    t = from_dict(layout_sheet({"id": 9, "student_id_digits": digits, "sections": [{**AD, "count": 100}]}))
    assert len(t.questions) == 101  # 100 answers + student_id
    beside = [q for q in t.questions if q.id != "student_id" and q.centers[..., 1].min() < 124]
    assert beside  # some columns start beside the ID block
    id_right = 30 + (digits - 1) * 6.5 + 2.25
    for q in beside:  # column starts a gap right of the ID bubbles; its first bubble is a label width (>= 9) further
        assert q.centers[..., 0].min() >= id_right + 8 + 9 - 1e-9


def _cap(spec_base, sec):
    lo, hi = 0, 300
    while lo < hi:
        mid = (lo + hi + 1) // 2
        try:
            layout_sheet({**spec_base, "sections": [{**sec, "count": mid}]})
            lo = mid
        except LayoutError:
            hi = mid - 1
    return lo


CAPS = {  # spec "Capacity": (paper, digits) -> T/F, A to C, A to D, A to E
    ("a4", 4): (180, 146, 112, 90), ("a4", 6): (180, 146, 112, 78), ("a4", 8): (168, 134, 112, 78),
    ("a4", 10): (168, 134, 100, 78), ("a4", 12): (156, 134, 100, 66),
    ("letter", 4): (168, 136, 104, 116), ("letter", 6): (168, 136, 104, 104), ("letter", 8): (156, 124, 104, 104),
    ("letter", 10): (156, 124, 92, 104), ("letter", 12): (144, 124, 92, 92),
}


@pytest.mark.parametrize("paper,digits", CAPS)
def test_capacity_pins(paper, digits):
    secs = [{"type": "true_false"}, {"type": "options", "options": 3}, AD, {"type": "options", "options": 5}]
    base = {"id": 9, "paper": paper, "student_id_digits": digits}
    assert tuple(_cap(base, s) for s in secs) == CAPS[paper, digits]


def test_a_quiz_that_fits_classic_keeps_its_exact_template():
    # 88 A to D (today's limit) has nothing beside the ID: every answer row is below y 124
    t = from_dict(layout_sheet({"id": 9, "sections": [{**AD, "count": 88}]}))
    assert all(q.centers[..., 1].min() > 124 for q in t.questions if q.id != "student_id")


def test_classic_layouts_unchanged():
    # 400 random specs that fit before the beside pass, frozen as sha256 of their sorted JSON
    for case in json.load(open(Path(__file__).parent / "data" / "classic_layouts.json")):
        got = hashlib.sha256(json.dumps(layout_sheet(case["spec"]), sort_keys=True).encode()).hexdigest()
        assert got == case["sha256"], case["spec"]
