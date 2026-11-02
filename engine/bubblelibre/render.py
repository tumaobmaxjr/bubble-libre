"""Render a template into a printable sheet (PNG or PDF)."""

from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from .template import Template, Text

ARUCO_DICT = cv2.aruco.DICT_5X5_1000
FONT = cv2.FONT_HERSHEY_SIMPLEX
_FONT_CAP_PX = 22.0  # approximate cap height of FONT at scale 1


def aruco_dictionary():
    return cv2.aruco.getPredefinedDictionary(ARUCO_DICT)


def render(t: Template, dpi: int = 300) -> np.ndarray:
    """Render the blank sheet as a grayscale uint8 image."""
    ppm = dpi / 25.4
    w, h = int(round(t.width_mm * ppm)), int(round(t.height_mm * ppm))
    img = np.full((h, w), 255, np.uint8)
    px = lambda v: int(round(v * ppm))  # noqa: E731

    d = aruco_dictionary()
    ids = t.marker_ids()
    for corner, sq in t.marker_squares_mm().items():
        x0, y0 = px(sq[0][0]), px(sq[0][1])
        side = px(t.marker_size_mm)
        img[y0 : y0 + side, x0 : x0 + side] = cv2.aruco.generateImageMarker(d, ids[corner], side)

    line = max(1, px(0.25))
    r = px(t.bubble_d_mm / 2)
    for q in t.questions:
        for (x, y) in q.centers.reshape(-1, 2):
            cv2.circle(img, (px(x), px(y)), r, 0, line, cv2.LINE_AA)

    for b in t.boxes:
        cv2.rectangle(img, (px(b.x), px(b.y)), (px(b.x + b.w), px(b.y + b.h)), 0, line, cv2.LINE_AA)

    texts = list(t.texts)
    if t.name_box:
        b = t.name_box
        cv2.line(img, (px(b.x), px(b.y + b.h)), (px(b.x + b.w), px(b.y + b.h)), 0, line, cv2.LINE_AA)
        texts.append(Text(b.x, b.y + b.h - 2.5, "Name:", 3.2))

    for txt in texts:
        scale = txt.size * ppm / _FONT_CAP_PX
        thick = max(1, int(round(scale * 1.6)))
        (tw, th), _ = cv2.getTextSize(txt.text, FONT, scale, thick)
        x = px(txt.x)
        if txt.align == "right":
            x -= tw
        elif txt.align == "center":
            x -= tw // 2
        y = px(txt.y) + th // 2  # y is the vertical centre of the text
        cv2.putText(img, txt.text, (x, y), FONT, scale, 0, thick, cv2.LINE_AA)

    # small footer so a printed sheet can be traced back to its template
    foot = f"BubbleLibre template {t.id}"
    scale = 2.0 * ppm / _FONT_CAP_PX
    cv2.putText(img, foot, (px(t.width_mm / 2 - 20), px(t.height_mm - t.marker_margin_mm - 2)), FONT, scale, 90, 1, cv2.LINE_AA)
    return img


def save(img: np.ndarray, path: str | Path, dpi: int = 300) -> None:
    path = Path(path)
    if path.suffix.lower() == ".pdf":
        Image.fromarray(img).convert("L").save(path, "PDF", resolution=dpi)
    else:
        cv2.imwrite(str(path), img)
