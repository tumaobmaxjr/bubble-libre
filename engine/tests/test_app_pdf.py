"""The app's printed PDF (written by app/test/sheet/pdf_test.dart) reads back with the reference engine."""

import json
import shutil
import subprocess
from pathlib import Path

import cv2
import pytest

from bubblelibre.layout import layout_sheet
from bubblelibre.scan import detect_markers, scan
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
