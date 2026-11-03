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


@pytest.mark.parametrize("sheet", ["20-abcd", "50-abcd", "10tf-20abcd"])
def test_ready_made_sheets_lay_out(sheet):
    t = from_dict(layout_sheet(json.load(open(SHEETS / f"{sheet}.json"))))
    assert t.question("student_id").shape == (10, 6)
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


@pytest.mark.parametrize("seed", [1, 2])
def test_laid_out_sheet_scans_back(seed):
    t = from_dict(layout_sheet(SPEC))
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
