"""Synthetic filled-sheet photos for tests (ADR-0007: they supplement the corpus, never replace it).

`fill` draws pen/pencil marks on a rendered sheet. `photograph` puts the sheet in a fake photo:
perspective, rotation, uneven light, a shadow, blur, noise and JPEG compression.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import cv2
import numpy as np

from .render import render
from .template import Question, Template

# mark kinds -> gray level range of the pencil stroke (0 = black, 255 = paper)
MARK_GRAY = {
    "pen": (25, 60),
    "pencil": (60, 125),
    "faint": (165, 180),   # should be flagged as ambiguous
    "erased": (205, 215),  # residue next to a real mark; should be flagged as erased
}


@dataclass
class Filled:
    image: np.ndarray                      # rendered sheet with marks, grayscale
    labels: dict                           # question id -> expected response
    expect_flags: set[str] = field(default_factory=set)


def draw_mark(img: np.ndarray, center_mm, t: Template, dpi: int, kind: str, rng: np.random.Generator) -> None:
    ppm = dpi / 25.4
    lo, hi = MARK_GRAY[kind]
    gray = int(rng.uniform(lo, hi))
    r = t.bubble_d_mm / 2 * ppm
    cx = center_mm[0] * ppm + rng.normal(0, 0.25 * ppm)
    cy = center_mm[1] * ppm + rng.normal(0, 0.25 * ppm)
    # work on a small patch around the bubble only
    pad = int(2 * r)
    x0, y0 = max(int(cx) - pad, 0), max(int(cy) - pad, 0)
    patch = img[y0 : int(cy) + pad, x0 : int(cx) + pad]
    mask = np.zeros_like(patch)
    # a few overlapping ellipses look more like a hand-filled bubble than one perfect disk
    for _ in range(4):
        ax = (int(r * rng.uniform(0.75, 1.0)), int(r * rng.uniform(0.75, 1.0)))
        off = rng.normal(0, 0.12 * r, 2)
        center = (int(cx + off[0]) - x0, int(cy + off[1]) - y0)
        cv2.ellipse(mask, center, ax, rng.uniform(0, 180), 0, 360, 255, -1, cv2.LINE_AA)
    a = mask.astype(np.float32) / 255.0
    a *= rng.uniform(0.85, 1.0, size=a.shape).astype(np.float32)  # graininess
    out = patch.astype(np.float32) * (1 - a) + np.minimum(patch, gray).astype(np.float32) * a
    patch[:] = np.clip(out, 0, 255).astype(np.uint8)


def random_response(q: Question, rng: np.random.Generator, blank_rate: float = 0.08):
    """A valid response for q, and the cells to fill for it."""
    rows, cols = q.shape
    if rng.random() < blank_rate and q.read_rule != "ranking":
        return (None if q.read_rule in ("single",) and rows == 1 else
                [None] * rows if q.read_rule == "single" else
                [] if q.read_rule == "multi" else ""), []
    if q.read_rule == "single":
        picks = [int(rng.integers(cols)) for _ in range(rows)]
        cells = [(r, c) for r, c in enumerate(picks)]
        vals = [q.col_labels[c] for c in picks]
        return (vals[0] if rows == 1 else vals), cells
    if q.read_rule == "multi":
        k = int(rng.integers(1, cols + 1))
        picks = sorted(rng.choice(cols, size=k, replace=False).tolist())
        return [q.col_labels[c] for c in picks], [(0, c) for c in picks]
    if q.read_rule == "digit_columns":
        picks = [int(rng.integers(rows)) for _ in range(cols)]
        return "".join(q.row_labels[r] for r in picks), [(r, c) for c, r in enumerate(picks)]
    if q.read_rule == "ranking":
        perm = rng.permutation(cols).tolist()  # perm[row] = position (col)
        order = [q.row_labels[r] for r in np.argsort(perm)]
        return order, [(r, p) for r, p in enumerate(perm)]
    raise ValueError(q.read_rule)


def fill(t: Template, rng: np.random.Generator, dpi: int = 300, ink: str = "pencil", hard: bool = False) -> Filled:
    """Fill every question with a random valid response.

    With hard=True, about 10% of single-choice questions get a problem the engine must flag:
    a faint mark, a double mark, or an erased mark next to the real one.
    """
    img = render(t, dpi)
    labels, expect = {}, set()
    for q in t.questions:
        value, cells = random_response(q, rng)
        problem = None
        if hard and q.read_rule == "single" and q.shape[0] == 1 and value is not None and rng.random() < 0.1:
            problem = rng.choice(["faint", "double", "erased"])
        for (r, c) in cells:
            draw_mark(img, q.centers[r, c], t, dpi, "faint" if problem == "faint" else ink, rng)
        if problem in ("double", "erased"):
            others = [c for c in range(q.shape[1]) if (0, c) not in cells]
            c = int(rng.choice(others))
            draw_mark(img, q.centers[0, c], t, dpi, ink if problem == "double" else "erased", rng)
        if problem:
            expect.add(q.id)
        labels[q.id] = value
    return Filled(img, labels, expect)


@dataclass
class Distortion:
    """Physical distortions a phone photo of a sheet can have, on top of the planar warp.

    curl_mm:    mid-page deviation of a bent page, in mm, after alignment (0 = flat).
    curl_axis:  "x" bends the page across its width, "y" across its height.
    curl_sign:  +1 or -1, the direction of the bend.
    lens_k:     radial lens distortion (fraction of the half-diagonal; phones correct most of it).
    sheet_px:   sheet height in the photo in pixels; 0 keeps the full sheet resolution.
    glare:      peak brightness added by a specular spot on the paper (0 = no glare).
    """

    curl_mm: float = 0.0
    curl_axis: str = "x"
    curl_sign: float = 1.0
    lens_k: float = 0.0
    sheet_px: int = 0
    glare: float = 0.0

    def to_dict(self) -> dict:
        return {k: round(v, 3) if isinstance(v, float) else v for k, v in vars(self).items()}


def sample_distortion(rng: np.random.Generator, level: str = "hard") -> Distortion:
    """A random distortion for a realism level. "basic" draws nothing from rng and adds no distortion.

    "hard" applies all four distortions to every photo; ranges are chosen so each is plausible for
    a phone photo of a sheet (see engine/README.md, "Realism levels"):
    - curl 1.5-2.5 mm: a sheet lying loose on a desk; mid-page deviation after alignment
    - lens ±0.02: residual distortion after the phone's own correction
    - sheet 1100-1400 px tall: a phone 2-3 m from the sheet, or a downscaled chat-app copy
    - glare on half the photos: a flash or a window reflection on the paper
    """
    if level == "basic":
        return Distortion()
    if level != "hard":
        raise ValueError(f"unknown realism level {level!r} (use 'basic' or 'hard')")
    return Distortion(
        curl_mm=float(rng.uniform(1.5, 2.5)),
        curl_axis=str(rng.choice(["x", "y"])),
        curl_sign=float(rng.choice([-1.0, 1.0])),
        lens_k=float(rng.uniform(-0.02, 0.02)),
        sheet_px=int(rng.integers(1100, 1401)),
        glare=float(rng.uniform(60, 140)) if rng.random() < 0.5 else 0.0,
    )


def bend_sheet(sheet: np.ndarray, d: Distortion, dpi: int) -> np.ndarray:
    """Bend the page: a smooth displacement that is zero at the page edges (so the markers stay put)
    and peaks mid-page at d.curl_mm. Works on the flat sheet, before the camera perspective."""
    h, w = sheet.shape
    amp = d.curl_mm * dpi / 25.4 * d.curl_sign
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    if d.curl_axis == "x":
        map_x, map_y = xx, yy - amp * np.sin(np.pi * xx / w)
    else:
        map_x, map_y = xx - amp * np.sin(np.pi * yy / h), yy
    return cv2.remap(sheet, map_x, map_y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def photograph(sheet: np.ndarray, rng: np.random.Generator, size=(3000, 4000), rotate180: bool | None = None,
               shadow: bool = True, cover_corner: bool = False, *, realism: str = "basic",
               distortion: Distortion | None = None, dpi: int | None = None,
               tint: tuple[float, float, float] = (0.92, 0.98, 1.0), exposure: float = 1.0) -> np.ndarray:
    """Place the sheet in a fake phone photo (BGR).

    realism="basic" (default) keeps the original planar photo. realism="hard" adds the distortions from
    sample_distortion(); pass `distortion` to set them explicitly. A curl needs `dpi`, the resolution the
    sheet was rendered at, to convert its size to pixels. `tint` scales B, G, R after clipping (white balance);
    `exposure` is a gain before the sensor clips (overexposure keeps black black).
    """
    W, H = size
    h, w = sheet.shape
    if rotate180 is None:
        rotate180 = rng.random() < 0.2
    if distortion is None:
        distortion = sample_distortion(rng, realism)
    d = distortion
    if d.curl_mm > 0 and dpi is None:
        raise ValueError("a curl needs dpi, the resolution the sheet was rendered at")
    if cover_corner:  # a thumb over one marker
        sheet = sheet.copy()
        s = int(0.12 * w)
        sheet[:s, :s] = 200
    if d.curl_mm > 0:
        sheet = bend_sheet(sheet, d, dpi)
    if d.sheet_px:  # a far phone: the sheet covers only sheet_px rows, so it is resampled down
        k = d.sheet_px / h
        sheet = cv2.resize(sheet, (max(1, round(w * k)), d.sheet_px), interpolation=cv2.INTER_AREA)
        h, w = sheet.shape

    # sheet corners -> random quad in the photo (fills ~70-85% of the frame, tilted)
    if d.sheet_px:
        scale = 1.0
    else:
        scale = rng.uniform(0.70, 0.85) * min(W / w, H / h)
    sw, sh = w * scale, h * scale
    cx, cy = W / 2 + rng.uniform(-0.04, 0.04) * W, H / 2 + rng.uniform(-0.04, 0.04) * H
    ang = np.deg2rad(rng.uniform(-12, 12) + (180 if rotate180 else 0))
    base = np.array([[-sw / 2, -sh / 2], [sw / 2, -sh / 2], [sw / 2, sh / 2], [-sw / 2, sh / 2]])
    rot = np.array([[np.cos(ang), -np.sin(ang)], [np.sin(ang), np.cos(ang)]])
    quad = base @ rot.T + [cx, cy]
    quad += rng.normal(0, 0.03 * min(sw, sh), quad.shape)  # perspective (camera not square to the page)
    # keep the whole sheet in view: a photo with a corner square cut off is a retake, not a test photo
    margin = 0.01 * min(W, H)
    half = np.abs(quad - [cx, cy]).max(axis=0)
    fit = min(1.0, (cx - margin) / half[0], (W - cx - margin) / half[0], (cy - margin) / half[1], (H - cy - margin) / half[1])
    quad = (quad - [cx, cy]) * fit + [cx, cy]
    src = np.array([[0, 0], [w, 0], [w, h], [0, h]], np.float32)
    M = cv2.getPerspectiveTransform(src, quad.astype(np.float32))

    desk = np.full((H, W), rng.uniform(70, 140), np.float32) + rng.normal(0, 6, (H, W)).astype(np.float32)
    paper = rng.uniform(225, 245)
    warped = cv2.warpPerspective(sheet.astype(np.float32) * (paper / 255.0), M, (W, H), flags=cv2.INTER_LINEAR,
                                 borderMode=cv2.BORDER_CONSTANT, borderValue=-1)
    img = np.where(warped >= 0, warped, desk)

    # uneven light: a linear gradient plus an optional soft shadow
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    gx, gy = rng.uniform(-1, 1, 2)
    grad = 1.0 - rng.uniform(0.1, 0.35) * ((gx * xx / W + gy * yy / H) - min(0, gx) - min(0, gy)) / (abs(gx) + abs(gy) + 1e-6)
    img *= grad
    if shadow:
        mask = np.zeros((H, W), np.float32)
        p = rng.uniform([0, 0], [W, H], (3, 2)).astype(np.int32)
        cv2.fillConvexPoly(mask, cv2.convexHull(np.vstack([p, [[0, 0]] if rng.random() < .5 else [[W, H]]]).astype(np.int32)), 1.0)
        mask = cv2.GaussianBlur(mask, (0, 0), 60)
        img *= 1.0 - rng.uniform(0.25, 0.45) * mask

    if d.lens_k:  # radial lens distortion, centred on the photo
        cx0, cy0 = W / 2, H / 2
        R = np.hypot(W, H) / 2
        dx, dy = (xx - cx0) / R, (yy - cy0) / R
        f = 1 + d.lens_k * (dx * dx + dy * dy)
        img = cv2.remap(img, (cx0 + (xx - cx0) * f).astype(np.float32), (cy0 + (yy - cy0) * f).astype(np.float32),
                        cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    if d.glare:  # a specular spot: light added on top of the paper and the marks
        gcx, gcy = rng.uniform(0.25, 0.75) * W, rng.uniform(0.25, 0.75) * H
        sig = rng.uniform(0.08, 0.16) * min(W, H)
        img += d.glare * np.exp(-((xx - gcx) ** 2 + (yy - gcy) ** 2) / (2 * sig * sig))
    img *= exposure
    sigma = rng.uniform(0.3, 1.6)
    img = cv2.GaussianBlur(img, (0, 0), sigma)
    img += rng.normal(0, 3.5, img.shape).astype(np.float32)
    img = np.clip(img, 0, 255).astype(np.uint8)
    bgr = cv2.merge([np.clip(img * f, 0, 255).astype(np.uint8) for f in tint])  # warm tint
    ok, buf = cv2.imencode(".jpg", bgr, [cv2.IMWRITE_JPEG_QUALITY, int(rng.integers(70, 92))])
    return cv2.imdecode(buf, cv2.IMREAD_COLOR)
