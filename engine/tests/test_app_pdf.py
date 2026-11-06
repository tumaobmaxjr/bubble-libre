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
