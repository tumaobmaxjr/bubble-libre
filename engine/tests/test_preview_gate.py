"""The preview-frame check the app calls before it allows the shutter (report real-scans §4)."""

from pathlib import Path

import cv2
import numpy as np

from bubblelibre import load
from bubblelibre.render import render
from bubblelibre.scan import preview_gate
from bubblelibre.synth import Distortion, bend_sheet

T = load(Path(__file__).parent.parent / "templates" / "sample-quiz.json")


def sheet():
    return cv2.copyMakeBorder(render(T, 200), 60, 60, 60, 60, cv2.BORDER_CONSTANT, value=255)


def test_a_flat_sheet_passes():
    assert preview_gate(sheet(), T)


def test_a_bowed_sheet_the_scan_can_read_passes():
    assert preview_gate(bend_sheet(sheet(), Distortion(curl_mm=4.0), 200), T)


def test_two_squares_fail():
    img = sheet()
    img[: img.shape[0] // 4] = 255
    assert not preview_gate(img, T)


def test_a_page_the_field_cannot_follow_fails():
    img = sheet()
    h, w = img.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    wave = (2.0 * 200 / 25.4) * np.sin(2 * np.pi * yy / (h / 6)) * ((yy > h / 5) & (yy < 4 * h / 5))
    assert not preview_gate(cv2.remap(img, xx + wave.astype(np.float32), yy, cv2.INTER_LINEAR, borderValue=255), T)


def test_a_photo_of_nothing_fails():
    assert not preview_gate(np.full((1600, 1200), 128, np.uint8), T)
