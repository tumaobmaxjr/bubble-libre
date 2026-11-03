"""The app's printed PDF (written by app/test/sheet/pdf_test.dart) reads back with the reference engine."""

import json
import shutil
import subprocess
from pathlib import Path

import cv2
import pytest

from bubblelibre.layout import layout_sheet
from bubblelibre.scan import scan
from bubblelibre.template import from_dict

ENGINE = Path(__file__).parent.parent
PDF = ENGINE.parent / "app" / "build" / "test-sheet.pdf"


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
