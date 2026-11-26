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
LETTER_DARKNESS = 0.55  # ink of a letter inside a bubble: 0 = paper, 1 = black (format 2 constant)
LETTER_CAP_MM = 2.0


def aruco_dictionary():
    return cv2.aruco.getPredefinedDictionary(ARUCO_DICT)


def _put(img, text: str, x: int, y: int, cap_px: float, align: str, color: int) -> None:
    """Draw text with its vertical centre at y; x is its left, right or centre edge."""
    scale = cap_px / _FONT_CAP_PX
    thick = max(1, int(round(scale * 1.6)))
    (tw, th), _ = cv2.getTextSize(text, FONT, scale, thick)
    if align == "right":
        x -= tw
    elif align == "center":
        x -= tw // 2
    cv2.putText(img, text, (x, y + th // 2), FONT, scale, color, thick, cv2.LINE_AA)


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
        if t.letters and txt.header:
            continue  # the letters inside the bubbles replace the column and digit labels
        _put(img, txt.text, px(txt.x), px(txt.y), txt.size * ppm, txt.align, 0)

    if t.letters:
        grey = round(255 * (1 - LETTER_DARKNESS))
        for q in t.questions:
            rows, cols = q.shape
            for r in range(rows):
                for c in range(cols):
                    lab = q.row_labels[r] if q.read_rule == "digit_columns" else q.col_labels[c]
                    x, y = q.centers[r, c]
                    _put(img, lab, px(x), px(y), LETTER_CAP_MM * ppm, "center", grey)

    # small footer so a printed sheet can be traced back to its template
    foot = f"BubbleLibre template {t.id}"
    scale = 2.0 * ppm / _FONT_CAP_PX
    cv2.putText(img, foot, (px(t.width_mm / 2 - 20), px(t.height_mm - t.marker_margin_mm - 2)), FONT, scale, 90, 1, cv2.LINE_AA)
    return img


def render_page(t: Template, dpi: int = 300, sheets: list[np.ndarray] | None = None) -> np.ndarray:
    """The A4 page as printed: `t.per_page` copies of the cut sheet, with dashed cut lines and "Cut here".
    `sheets` replaces the first copies with filled-in renders of the same sheet."""
    ppm = dpi / 25.4
    px = lambda v: int(round(v * ppm))  # noqa: E731
    blank = render(t, dpi)
    sh, sw = blank.shape
    cols = 2 if t.per_page == 4 else 1
    page = np.full((px(297), px(210)), 255, np.uint8)
    for i in range(t.per_page):
        y, x = px(i // cols * t.height_mm), px(i % cols * t.width_mm)
        dst = page[y : y + sh, x : x + sw]  # the last copy may be a pixel short of the page
        sheet = sheets[i] if sheets and i < len(sheets) else blank
        dst[:] = sheet[: dst.shape[0], : dst.shape[1]]
    dash, gap, w = px(3), px(2), max(1, px(0.4))
    grey = 0x5A

    def dashed(x0, y0, x1, y1):
        n = max(x1 - x0, y1 - y0)
        ux, uy = (x1 - x0) / n, (y1 - y0) / n
        for d in range(0, n, dash + gap):
            e = min(d + dash, n)
            cv2.line(page, (round(x0 + ux * d), round(y0 + uy * d)), (round(x0 + ux * e), round(y0 + uy * e)), grey, w)

    rows = int(297 // t.height_mm)
    cuts = [px(k * t.height_mm) for k in range(1, rows)]
    for y in cuts:
        dashed(0, y, page.shape[1], y)
    if cols == 2:
        dashed(px(t.width_mm), 0, px(t.width_mm), px(rows * t.height_mm))
    for y in cuts:  # labels last, so no line runs through them
        cv2.rectangle(page, (px(105) - px(12), y - px(2)), (px(105) + px(12), y + px(2)), 255, -1)
        _put(page, "Cut here", px(105), y, 2.2 * ppm, "center", grey)
    return page


def save(img: np.ndarray, path: str | Path, dpi: int = 300) -> None:
    path = Path(path)
    if path.suffix.lower() == ".pdf":
        Image.fromarray(img).convert("L").save(path, "PDF", resolution=dpi)
    else:
        cv2.imwrite(str(path), img)
