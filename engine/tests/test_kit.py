import json
import shutil
import subprocess
from pathlib import Path

import cv2
import numpy as np
import pytest

from bubblelibre import load, scan
from bubblelibre.cli import main
from bubblelibre.evaluate import evaluate_dir
from bubblelibre import evaluate
from bubblelibre.kit import draw_plan, extract_frames, fill_plan
from bubblelibre.layout import layout_sheet
from bubblelibre.scan import ScanError, UncutSheet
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


# ---------------------------------------------------------------------------
# Half-page kit (2 per A4), the eval changes that go with it
# ---------------------------------------------------------------------------

HALF_SPEC = Path(__file__).parent.parent / "sheets" / "half-20-abcd.json"
HALF_ARGS = ["--count", "12", "--uncut", "3", "--glare", "3", "--seed", "7"]


@pytest.fixture(scope="module")
def half_kit(tmp_path_factory):
    out = tmp_path_factory.mktemp("half")
    assert main(["kit", str(HALF_SPEC), str(out), *HALF_ARGS]) == 0
    return out


def _half_t():
    return from_dict(layout_sheet(json.loads(HALF_SPEC.read_text())))


def _rasterize(pdf, tmp_path, dpi=200):
    subprocess.run(["pdftoppm", "-r", str(dpi), "-gray", "-png", str(pdf), str(tmp_path / "pg")], check=True)
    return [cv2.imread(str(p), cv2.IMREAD_GRAYSCALE) for p in sorted(tmp_path.glob("pg-*.png"))]


def _halves(page, t):
    cut = int(round(t.height_mm / 297 * page.shape[0]))
    return [page[:cut], page[cut:2 * cut]]


def _check_reads(res, label):
    for qid, want in label["responses"].items():
        assert res.responses[qid] == want or qid in res.flagged(), qid


def test_half_kit_writes_uncut_and_glare_pages(half_kit):
    for name in ("template.json", "template-full.json", "blank.pdf", "filled.pdf", "uncut.pdf", "glare.pdf",
                 "how-to.pdf", "KIT.md", "s01.json", "s12.json", "u01.json", "u03.json", "g01.json", "g06.json"):
        assert (half_kit / name).exists(), name
    assert not (half_kit / "template-A.json").exists() and not (half_kit / "s13.json").exists()
    t = load(half_kit / "template.json")
    assert t.per_page == 2 and not t.letters
    labels = json.loads((half_kit / "s05.json").read_text())
    assert "variant" not in labels
    u = json.loads((half_kit / "u01.json").read_text())
    top, blank = u["copies"]
    assert set(top["responses"]) == set(blank["responses"]) == {q.id for q in t.questions}
    assert all(v is None for v in blank["responses"].values())
    assert sorted(json.loads((half_kit / f"g0{i}.json").read_text())["light"] for i in (1, 2, 3)) == \
        ["shine", "window", "yellow"]
    assert json.loads((half_kit / "g04.json").read_text())["light"] in ("shine", "window", "yellow")
    assert load(half_kit / "template-full.json").per_page == 1
    assert json.loads((half_kit / "s01.json").read_text())["marks"] == "hand"
    assert json.loads((half_kit / "s07.json").read_text())["marks"] == "hand"
    assert json.loads((half_kit / "s08.json").read_text())["marks"] == "printed"


def test_half_kit_guide_tells_the_teacher_what_to_do(half_kit):
    text = (half_kit / "KIT.md").read_text()
    for needle in ("100%", "4 mm", "tear", "Realme", "sNN-realme", "uNN-realme", "g01-realme", "39 videos", "51 videos",
                   "shine", "window", "yellow", "Do not cut"):
        assert needle in text, needle


@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
def test_kit_labels_match_filled_pages(half_kit, tmp_path):
    t = _half_t()
    pages = _rasterize(half_kit / "filled.pdf", tmp_path)
    hand = {1, 7}
    numbers = [n for n in range(1, 13) if n not in hand]
    assert len(pages) == len(numbers) // 2
    halves = [h for p in pages for h in _halves(p, t)]
    for n, img in zip(numbers, halves):
        _check_reads(scan(img, t), json.loads((half_kit / f"s{n:02d}.json").read_text()))


@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
def test_uncut_and_glare_pages_match_their_labels(half_kit, tmp_path):
    t = _half_t()
    (tmp_path / "u").mkdir()
    pages = _rasterize(half_kit / "uncut.pdf", tmp_path / "u")
    assert len(pages) == 3
    u = json.loads((half_kit / "u01.json").read_text())
    with pytest.raises(UncutSheet):
        scan(pages[0], t)
    top, bottom = _halves(pages[0], t)
    _check_reads(scan(top, t), u["copies"][0])
    res = scan(bottom, t)
    assert all(v is None for q, v in res.responses.items() if q != "student_id")
    (tmp_path / "g").mkdir()
    gpages = _rasterize(half_kit / "glare.pdf", tmp_path / "g")
    full = load(half_kit / "template-full.json")
    g4 = json.loads((half_kit / "g04.json").read_text())
    _check_reads(scan(gpages[-3], full), g4)
    _check_reads(scan(_halves(gpages[0], t)[0], t), json.loads((half_kit / "g01.json").read_text()))


def _half_photo(seed, size=(2000, 1500)):
    t = _half_t()
    labels, expect, marks, _ = fill_plan(t, np.random.default_rng(seed))
    rng = np.random.default_rng(seed)
    return t, labels, expect, photograph(draw_plan(t, marks, DPI, rng), rng, size=size)


def test_eval_copies_label_accepts_either_copy(tmp_path):
    t, labels, expect, img = _half_photo(3)
    cv2.imwrite(str(tmp_path / "u01-pixel-lamp-f001.jpg"), img)
    top = {"responses": labels, "expect_flags": sorted(expect)}
    blank = {"responses": {q: None for q in labels}, "expect_flags": []}
    (tmp_path / "u01.json").write_text(json.dumps({"copies": [blank, top]}))
    report = evaluate_dir(tmp_path, {t.id: t})
    assert report.photos == 1 and not report.unreadable and not report.silent_errors
    (tmp_path / "u01.json").write_text(json.dumps({"copies": [blank]}))
    assert evaluate_dir(tmp_path, {t.id: t}).silent_errors  # a wrong copy is still a silent error


def test_eval_finds_labels_one_folder_up(tmp_path):
    t, labels, expect, img = _half_photo(4)
    (tmp_path / "frames").mkdir()
    cv2.imwrite(str(tmp_path / "frames" / "s05-pixel-lamp-f001.jpg"), img)
    (tmp_path / "s05.json").write_text(json.dumps({"responses": labels, "expect_flags": sorted(expect)}))
    report = evaluate_dir(tmp_path / "frames", {t.id: t})
    assert report.photos == 1 and not report.unlabelled


def test_eval_refuses_zero_photos(tmp_path, capsys):
    t = _half_t()
    (tmp_path / "template.json").write_text(json.dumps(layout_sheet(json.loads(HALF_SPEC.read_text()))))
    assert main(["eval", str(tmp_path), str(tmp_path / "template.json")]) != 0
    assert "no labelled photos" in capsys.readouterr().err
    cv2.imwrite(str(tmp_path / "s09-pixel-lamp.jpg"), _half_photo(1)[3])  # a photo with no label file
    assert main(["eval", str(tmp_path), str(tmp_path / "template.json")]) != 0
    assert "no label" in capsys.readouterr().err


def test_eval_shadow_counts_otherwise_readable_marker_fit(tmp_path, monkeypatch):
    t, labels, expect, img = _half_photo(5)
    for i in (1, 2):
        cv2.imwrite(str(tmp_path / f"s05-pixel-lamp-f{i:03d}.jpg"), img)
    (tmp_path / "s05.json").write_text(json.dumps({"responses": labels, "expect_flags": sorted(expect)}))
    ok = evaluate_dir(tmp_path, {t.id: t}).to_dict()
    assert ok["refusals"] == {} and ok["marker_fit_otherwise_readable"] == 0 and ok["marker_fit_refused_share"] == 0
    monkeypatch.setattr(evaluate, "MAX_MARKER_FIT_MM", 0.0)  # every photo now counts as over the bound
    d = evaluate_dir(tmp_path, {t.id: t}).to_dict()
    assert d["refusals"] == {"marker_fit": 2} and d["read_rate"] == 0
    assert d["marker_fit_otherwise_readable"] == 2 and d["marker_fit_refused_share"] == 1.0
    assert d["marker_fit_shadow"]["photos"] == 2 and d["marker_fit_shadow"]["silent_errors"] == 0
    fit = d["marker_fit_mm"]
    assert 0 < fit["median"] <= fit["p95"] <= fit["p99"] <= fit["max"]


def test_eval_reports_glare_group(tmp_path):
    t, labels, expect, img = _half_photo(6)
    cv2.imwrite(str(tmp_path / "s05-pixel-lamp.jpg"), img)
    cv2.imwrite(str(tmp_path / "g01-pixel-shine.jpg"), img)
    cv2.imwrite(str(tmp_path / "g01-pixel-shine-2.jpg"), np.full_like(img, 255))  # a washed-out frame is refused
    label = {"responses": labels, "expect_flags": sorted(expect)}
    (tmp_path / "s05.json").write_text(json.dumps(label))
    (tmp_path / "g01.json").write_text(json.dumps({**label, "light": "shine"}))
    d = evaluate_dir(tmp_path, {t.id: t}).to_dict()
    assert d["photos"] == 1                                    # glare photos are their own group
    g = d["glare"]
    assert g["photos"] == 2 and g["read_rate"] == 0.5 and g["silent_errors"] == 0
    assert g["refusals"] and "flag_rate" in g
