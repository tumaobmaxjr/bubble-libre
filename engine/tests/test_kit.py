import json
from pathlib import Path

import numpy as np

from bubblelibre import load, scan
from bubblelibre.cli import main
from bubblelibre.evaluate import evaluate_dir
from bubblelibre.kit import draw_plan, extract_frames, fill_plan
from bubblelibre.layout import layout_sheet
from bubblelibre.synth import photograph
from bubblelibre.template import from_dict

SPEC = Path(__file__).parent.parent / "sheets" / "50-abcd.json"
DPI = 200


def test_kit_writes_sheet_instructions_and_labels(tmp_path):
    assert main(["kit", str(SPEC), str(tmp_path), "--count", "3", "--seed", "1"]) == 0
    for name in ("template.json", "sheet.pdf", "how-to.pdf", "filled.pdf", "s01.json", "s02.json", "s03.json"):
        assert (tmp_path / name).exists(), name
    t = load(tmp_path / "template.json")
    label = json.loads((tmp_path / "s01.json").read_text())
    assert set(label["responses"]) == {q.id for q in t.questions}
    assert len(label["expect_flags"]) == 3                     # one faint, one double, one erased per sheet
    assert len(label["responses"]["student_id"]) == 6
    assert label["marks"] == "hand"                             # sheet 1 is shaded by hand, the rest are printed
    assert json.loads((tmp_path / "s02.json").read_text())["marks"] == "printed"


def test_kit_is_reproducible(tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    for d in (a, b):
        main(["kit", str(SPEC), str(d), "--count", "2", "--seed", "7"])
    assert (a / "s02.json").read_text() == (b / "s02.json").read_text()


def test_sheet_filled_from_the_plan_matches_its_label():
    """The labels must describe exactly what the instructions tell the person to mark."""
    t = from_dict(layout_sheet(json.loads(SPEC.read_text())))
    labels, expect, marks, lines = fill_plan(t, np.random.default_rng(3))
    rng = np.random.default_rng(0)
    img = draw_plan(t, marks, DPI, rng)
    res = scan(photograph(img, rng, size=(2000, 2700)), t)
    for qid, want in labels.items():
        assert res.responses[qid] == want or qid in res.flagged(), qid
    assert expect <= res.flagged() | {q for q in expect if res.responses[q] == labels[q]}
    assert any("faint" in line for line in lines) and any("erase" in line for line in lines)


def test_eval_uses_sheet_label_for_every_photo_of_that_sheet(tmp_path):
    t = from_dict(layout_sheet(json.loads(SPEC.read_text())))
    labels, expect, marks, _ = fill_plan(t, np.random.default_rng(4))
    rng = np.random.default_rng(1)
    img = draw_plan(t, marks, DPI, rng)
    import cv2
    for name in ("s05-pixel-lamp", "s05-pixel-window"):
        cv2.imwrite(str(tmp_path / f"{name}.jpg"), photograph(img, rng, size=(2000, 2700)))
    (tmp_path / "s05.json").write_text(json.dumps({"responses": labels, "expect_flags": sorted(expect)}))
    report = evaluate_dir(tmp_path, {t.id: t})
    assert report.photos == 2 and not report.silent_errors


def test_video_frames_become_labelled_photos(tmp_path):
    """A video of one kit sheet: every extracted frame is named after the video, so eval finds sNN.json."""
    import cv2
    t = from_dict(layout_sheet(json.loads(SPEC.read_text())))
    labels, expect, marks, _ = fill_plan(t, np.random.default_rng(4))
    rng = np.random.default_rng(2)
    img = draw_plan(t, marks, DPI, rng)
    video = tmp_path / "s05-pixel-lamp.mp4"
    w = cv2.VideoWriter(str(video), cv2.VideoWriter_fourcc(*"mp4v"), 10, (1500, 2000))
    for _ in range(12):  # 1.2 s at 10 fps
        w.write(photograph(img, rng, size=(1500, 2000)))
    w.release()
    corpus = tmp_path / "corpus"
    assert main(["frames", str(video), str(corpus), "--every", "0.5"]) == 0
    assert sorted(p.name for p in corpus.iterdir()) == [f"s05-pixel-lamp-f{i:03d}.jpg" for i in (1, 2, 3)]
    (corpus / "s05.json").write_text(json.dumps({"responses": labels, "expect_flags": sorted(expect)}))
    report = evaluate_dir(corpus, {t.id: t})
    assert report.photos == 3 and not report.silent_errors
