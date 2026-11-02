import json
from pathlib import Path

import numpy as np

from bubblelibre import load, scan
from bubblelibre.cli import main
from bubblelibre.evaluate import evaluate_dir
from bubblelibre.kit import fill_plan
from bubblelibre.layout import layout_sheet
from bubblelibre.render import render
from bubblelibre.synth import draw_mark, photograph
from bubblelibre.template import from_dict

SPEC = Path(__file__).parent.parent / "sheets" / "50-abcd.json"
DPI = 200


def test_kit_writes_sheet_instructions_and_labels(tmp_path):
    assert main(["kit", str(SPEC), str(tmp_path), "--count", "3", "--seed", "1"]) == 0
    for name in ("template.json", "sheet.pdf", "fill-sheets.pdf", "s01.json", "s02.json", "s03.json"):
        assert (tmp_path / name).exists(), name
    t = load(tmp_path / "template.json")
    label = json.loads((tmp_path / "s01.json").read_text())
    assert set(label["responses"]) == {q.id for q in t.questions}
    assert len(label["expect_flags"]) == 3                     # one faint, one double, one erased per sheet
    assert len(label["responses"]["student_id"]) == 6


def test_kit_is_reproducible(tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    for d in (a, b):
        main(["kit", str(SPEC), str(d), "--count", "2", "--seed", "7"])
    assert (a / "s02.json").read_text() == (b / "s02.json").read_text()


def test_sheet_filled_from_the_plan_matches_its_label():
    """The labels must describe exactly what the instructions tell the person to mark."""
    t = from_dict(layout_sheet(json.loads(SPEC.read_text())))
    labels, expect, marks, lines = fill_plan(t, np.random.default_rng(3))
    img = render(t, DPI)
    rng = np.random.default_rng(0)
    for qid, r, c, kind in marks:
        draw_mark(img, t.question(qid).centers[r, c], t, DPI, kind, rng)
    res = scan(photograph(img, rng, size=(2000, 2700)), t)
    for qid, want in labels.items():
        assert res.responses[qid] == want or qid in res.flagged(), qid
    assert expect <= res.flagged() | {q for q in expect if res.responses[q] == labels[q]}
    assert any("faint" in line for line in lines) and any("erase" in line for line in lines)


def test_eval_uses_sheet_label_for_every_photo_of_that_sheet(tmp_path):
    t = from_dict(layout_sheet(json.loads(SPEC.read_text())))
    labels, expect, marks, _ = fill_plan(t, np.random.default_rng(4))
    img = render(t, DPI)
    rng = np.random.default_rng(1)
    for qid, r, c, kind in marks:
        draw_mark(img, t.question(qid).centers[r, c], t, DPI, kind, rng)
    import cv2
    for name in ("s05-pixel-lamp", "s05-pixel-window"):
        cv2.imwrite(str(tmp_path / f"{name}.jpg"), photograph(img, rng, size=(2000, 2700)))
    (tmp_path / "s05.json").write_text(json.dumps({"responses": labels, "expect_flags": sorted(expect)}))
    report = evaluate_dir(tmp_path, {t.id: t})
    assert report.photos == 2 and not report.silent_errors
