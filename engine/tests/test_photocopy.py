"""A photocopied sheet (Task 10 paper gate): the very faint q15 mark of kit sheet 11 must be flagged, never a blank.

The 7 Realme frames that read it as a confident blank (ADR-0005, 2026-12-05 note). The copier lightened the printed
ink and dropped the faint pencil grey into the empty bubbles' noise, so no fill-score band can see it; the washed-out
markers are what tells the engine not to trust a blank.
"""

import json
from pathlib import Path

import cv2
import pytest

from bubblelibre.render import render
from bubblelibre.scan import WASHED_INK, align, darkness_map, detect_markers, marker_ink, scan
from bubblelibre.template import load

DIR = Path(__file__).parent.parent.parent / "app" / "test" / "fixtures" / "photocopy"
FRAMES = sorted(DIR.glob("*.jpg"))
LABEL = json.loads((DIR / "s11.json").read_text())


def test_the_seven_frames_are_there():
    assert len(FRAMES) == 7


@pytest.mark.parametrize("frame", FRAMES, ids=lambda p: p.stem)
def test_photocopy_faint_mark_is_flagged(frame):
    res = scan(cv2.imread(str(frame)), load(DIR / "template.json"))
    assert "q15" in res.flagged()
    silent = [q for q, want in LABEL["responses"].items() if q not in res.flagged() and res.responses[q] != want]
    assert silent == []


def test_printed_markers_are_not_washed_out():
    t = load(DIR / "template.json")
    img = render(t, 200)
    aligned = align(img, t, detect_markers(img))[0]
    assert marker_ink(darkness_map(aligned, t.bubble_d_mm), t) > WASHED_INK + 0.2


def test_photocopy_markers_are_washed_out():
    t = load(DIR / "template.json")
    for f in FRAMES:
        gray = cv2.imread(str(f), cv2.IMREAD_GRAYSCALE)
        aligned = align(gray, t, detect_markers(gray))[0]
        assert marker_ink(darkness_map(aligned, t.bubble_d_mm), t) < WASHED_INK, f.name
