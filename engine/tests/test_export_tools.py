"""The app fixture exporter's helpers (engine/tools/export_app_fixtures.py)."""

import importlib.util
import json
from pathlib import Path

import numpy as np

from bubblelibre.layout import layout_sheet
from bubblelibre.scan import PX_PER_MM
from bubblelibre.template import from_dict

ENGINE = Path(__file__).parent.parent
_spec = importlib.util.spec_from_file_location("export_app_fixtures", ENGINE / "tools" / "export_app_fixtures.py")
export = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(export)


def _span(q, rows):
    pts = q.centers[rows].reshape(-1, 2)
    return pts.min(0), pts.max(0)


def _template():
    return from_dict(layout_sheet(json.loads((ENGINE / "sheets" / "20-abcd.json").read_text())))


def test_flag_crop_shows_the_whole_row_so_marks_can_be_compared():
    t = _template()
    aligned = np.zeros((int(t.height_mm * PX_PER_MM), int(t.width_mm * PX_PER_MM)), np.uint8)
    q = t.question("q12")
    crop = export.flag_crop(aligned, q, [(0, 2)])
    lo, hi = _span(q, [0])
    assert crop.shape[1] >= int((hi[0] - lo[0] + 8) * PX_PER_MM) - 1


def test_flag_crop_of_a_number_shows_the_whole_question():
    t = _template()
    aligned = np.zeros((int(t.height_mm * PX_PER_MM), int(t.width_mm * PX_PER_MM)), np.uint8)
    q = t.question("student_id")
    assert q.read_rule == "digit_columns"
    crop = export.flag_crop(aligned, q, [(3, 1)])
    lo, hi = _span(q, slice(None))
    assert crop.shape[0] >= int((hi[1] - lo[1] + 8) * PX_PER_MM) - 1
    assert crop.shape[1] >= int((hi[0] - lo[0] + 8) * PX_PER_MM) - 1
