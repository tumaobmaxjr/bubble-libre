"""The app's printed PDF (written by app/test/sheet/pdf_test.dart) reads back with the reference engine."""

import json
import shutil
import subprocess
from pathlib import Path

import cv2
import pytest

from bubblelibre.layout import layout_sheet
from bubblelibre.scan import UncutSheet, detect_markers, scan
from bubblelibre.template import from_dict

ENGINE = Path(__file__).parent.parent
BUILD = ENGINE.parent / "app" / "build"
PDF = BUILD / "test-sheet.pdf"
LONG_NAME_PDF = BUILD / "test-longname.pdf"


@pytest.mark.skipif(not PDF.exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
def test_app_pdf_scans_blank(tmp_path):
    subprocess.run(["pdftoppm", "-r", "200", "-gray", "-singlefile", "-png", str(PDF), str(tmp_path / "sheet")],
                   check=True)
    image = cv2.imread(str(tmp_path / "sheet.png"), cv2.IMREAD_GRAYSCALE)
    t = from_dict(layout_sheet(json.loads((ENGINE / "sheets" / "50-abcd.json").read_text())))
    res = scan(image, t)
    assert res.template_id == 1002
    assert all(res.responses[f"q{n}"] is None for n in range(1, 51))
    assert [(f.question_id, f.reason) for f in res.flags] == [("student_id", "blank")]


@pytest.mark.skipif(not LONG_NAME_PDF.exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
@pytest.mark.parametrize("dpi", [100, 150, 200, 300])
def test_long_quiz_name_never_reaches_markers(tmp_path, dpi):
    subprocess.run(["pdftoppm", "-r", str(dpi), "-gray", "-singlefile", "-png", str(LONG_NAME_PDF),
                    str(tmp_path / "sheet")], check=True)
    image = cv2.imread(str(tmp_path / "sheet.png"), cv2.IMREAD_GRAYSCALE)
    assert len(detect_markers(image)) == 4


INFO_PDFS = ["test-info.pdf", "test-info-twelve.pdf", "test-info-long.pdf", "test-info-several.pdf"]


@pytest.mark.skipif(not (BUILD / INFO_PDFS[0]).exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
@pytest.mark.parametrize("dpi", [100, 150, 200, 300])
@pytest.mark.parametrize("name", INFO_PDFS)
def test_header_and_panel_never_add_a_marker(tmp_path, name, dpi):
    """The board's header, legend and teacher's note are new ink: exactly the 4 real markers must be found."""
    subprocess.run(["pdftoppm", "-r", str(dpi), "-gray", "-singlefile", "-png", str(BUILD / name), str(tmp_path / "sheet")],
                   check=True)
    image = cv2.imread(str(tmp_path / "sheet.png"), cv2.IMREAD_GRAYSCALE)
    assert len(detect_markers(image)) == 4


@pytest.mark.skipif(not (BUILD / INFO_PDFS[0]).exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
@pytest.mark.parametrize("name", ["test-info.pdf", "test-info-twelve.pdf", "test-info-long.pdf"])
def test_header_and_panel_do_not_change_the_reading(tmp_path, name):
    subprocess.run(["pdftoppm", "-r", "200", "-gray", "-singlefile", "-png", str(BUILD / name), str(tmp_path / "sheet")], check=True)
    image = cv2.imread(str(tmp_path / "sheet.png"), cv2.IMREAD_GRAYSCALE)
    digits = 12 if "twelve" in name else 6
    spec = json.loads((ENGINE / "sheets" / "50-abcd.json").read_text())
    spec["student_id_digits"] = digits
    res = scan(image, from_dict(layout_sheet(spec)))
    assert all(res.responses[f"q{n}"] is None for n in range(1, 51))
    assert [(f.question_id, f.reason) for f in res.flags] == [("student_id", "blank")]


HALF_PDF = BUILD / "test-half.pdf"
# the same quiz app/test/sheet/pdf_test.dart prints two per A4
HALF_SPEC = {"id": 11, "name": "Half", "per_page": 2, "sections": [{"type": "options", "options": 4, "count": 20}]}


@pytest.mark.skipif(not HALF_PDF.exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
@pytest.mark.parametrize("dpi", [100, 150, 200, 300])
@pytest.mark.parametrize("half", [0, 1])
def test_app_half_pdf_each_half_scans_blank(tmp_path, half, dpi):
    subprocess.run(["pdftoppm", "-r", str(dpi), "-gray", "-singlefile", "-png", str(HALF_PDF), str(tmp_path / "page")],
                   check=True)
    page = cv2.imread(str(tmp_path / "page.png"), cv2.IMREAD_GRAYSCALE)
    cut = round(148.5 / 25.4 * dpi)
    image = page[:cut] if half == 0 else page[cut:]
    assert len(detect_markers(image)) == 4  # none from the scissors or the cut line
    res = scan(image, from_dict(layout_sheet(HALF_SPEC)))
    assert res.template_id == 11
    assert all(res.responses[f"q{n}"] is None for n in range(1, 21))
    assert [(f.question_id, f.reason) for f in res.flags] == [("student_id", "blank")]


@pytest.mark.skipif(not HALF_PDF.exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
def test_app_half_pdf_uncut_refused(tmp_path):
    subprocess.run(["pdftoppm", "-r", "200", "-gray", "-singlefile", "-png", str(HALF_PDF), str(tmp_path / "page")],
                   check=True)
    page = cv2.imread(str(tmp_path / "page.png"), cv2.IMREAD_GRAYSCALE)
    with pytest.raises(UncutSheet):
        scan(page, from_dict(layout_sheet(HALF_SPEC)))


# the 100-item sheets app/test/sheet/pdf_test.dart prints (columns beside the ID block)
@pytest.mark.skipif(not (BUILD / "test-100.pdf").exists(), reason="run `flutter test test/sheet/pdf_test.dart` in app/ first")
@pytest.mark.skipif(shutil.which("pdftoppm") is None, reason="needs pdftoppm (poppler)")
@pytest.mark.parametrize("name,digits", [("test-100", 6), ("test-100-12d", 12)])
def test_app_100_item_pdf_scans_back_blank(tmp_path, name, digits):
    subprocess.run(["pdftoppm", "-r", "254", "-gray", "-singlefile", "-png", str(BUILD / f"{name}.pdf"),
                    str(tmp_path / "sheet")], check=True)
    image = cv2.imread(str(tmp_path / "sheet.png"), cv2.IMREAD_GRAYSCALE)
    spec = {"id": 12, "name": "Hundred", "student_id_digits": digits, "sections": [{"type": "options", "options": 4, "count": 100}]}
    res = scan(image, from_dict(layout_sheet(spec)))
    assert res.template_id == 12
    assert all(res.responses[f"q{n}"] is None for n in range(1, 101))  # no printed ink read as a mark
    assert [(f.question_id, f.reason) for f in res.flags] == [("student_id", "blank")]
