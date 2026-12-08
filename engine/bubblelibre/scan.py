"""The scan pipeline: photo -> responses and flags.

1. detect markers            (ADR-0001)
2. alignment into template space via a homography
3. flatten lighting           (divide by a background estimate)
4. per-question local shift   (absorbs paper curl and small misregistration)
5. fill score per bubble
6. per-sheet thresholds       (ADR-0005)
7. read rules -> responses and flags (ADR-0004)
"""

from __future__ import annotations

from dataclasses import dataclass, field, replace
from typing import Any, Mapping

import cv2
import numpy as np

from .render import aruco_dictionary
from .template import MARKER_BLOCK, Template, decode_marker

PX_PER_MM = 8.0          # resolution of template space after alignment
DETECT_MAX_SIDE = 2400   # photos are downscaled to this for marker detection
SEARCH_MM = 3.0          # max local shift searched per question (covers a ~2.5 mm page bend; bubbles are 6 mm apart)


class ScanError(Exception):
    """The photo could not be read at all (no sheet, unknown template...)."""


class UncutSheet(ScanError):
    """A multi-up page photographed before cutting: two or more copies' markers in view."""


def _uncut(t: Template) -> UncutSheet:
    return UncutSheet("Cut the page into 4 first" if t.per_page == 4 else "Cut the sheet in half first")


class MarkerFit(ScanError):
    """The four markers don't fit one flat copy: mixed copies of a multi-up page, or a bad marker."""


# Every mix of copies misses by > 3.4 mm; real read frames reach 1.84 mm (half) and 1.49 mm (full) (ADR-0009).
MAX_MARKER_FIT_MM = 2.0


@dataclass
class Flag:
    question_id: str
    reason: str  # ambiguous | multiple | blank | erased | invalid_rank | low_contrast | faded | circled | stroke
    cells: list[tuple[int, int]]  # (row, col) bubbles involved
    suggestion: Any = None  # the engine's best guess, for the teacher to confirm

    def to_dict(self) -> dict:
        return {"question": self.question_id, "reason": self.reason,
                "cells": [list(c) for c in self.cells], "suggestion": self.suggestion}


@dataclass
class Thresholds:
    empty: float   # typical fill score of an empty bubble on this sheet
    filled: float  # typical fill score of a mark on this sheet
    ghost: float   # above this, an "empty" bubble still shows a trace (possible erasure)
    low: float     # below this: empty
    high: float    # at or above this: mark; between low and high: uncertain


@dataclass
class ScanResult:
    template_id: int
    responses: dict[str, Any]
    flags: list[Flag]
    fill_scores: dict[str, np.ndarray]
    thresholds: Thresholds
    markers_found: int
    aligned: np.ndarray | None = field(default=None, repr=False)
    shifts: dict[str, tuple[float, float]] = field(default_factory=dict, repr=False)
    marker_fit_mm: float | None = None  # largest marker-corner miss of the fit, mm

    def flagged(self) -> set[str]:
        return {f.question_id for f in self.flags}

    def to_dict(self) -> dict:
        t = self.thresholds
        return {
            "template_id": self.template_id,
            "responses": self.responses,
            "flags": [f.to_dict() for f in self.flags],
            "markers_found": self.markers_found,
            "thresholds": {k: round(v, 3) for k, v in vars(t).items()},
        }


# ---------------------------------------------------------------------------
# 1-2. markers and alignment
# ---------------------------------------------------------------------------

def _to_gray(image: np.ndarray) -> np.ndarray:
    if image.ndim == 3:
        return cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    return image


def detect_markers(gray: np.ndarray) -> list[tuple[int, np.ndarray]]:
    """Return (marker id, (4, 2) corners in photo pixels) for every marker found."""
    scale = min(1.0, DETECT_MAX_SIDE / max(gray.shape))
    small = cv2.resize(gray, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA) if scale < 1 else gray
    params = cv2.aruco.DetectorParameters()
    params.cornerRefinementMethod = cv2.aruco.CORNER_REFINE_SUBPIX
    det = cv2.aruco.ArucoDetector(aruco_dictionary(), params)
    corners, ids, _ = det.detectMarkers(small)
    if ids is None:
        return []
    return [(int(i), c.reshape(4, 2).astype(np.float64) / scale) for i, c in zip(ids.ravel(), corners)]


def identify_template(markers: list[tuple[int, np.ndarray]],
                      templates: Mapping[int, Template]) -> Template:
    # corners 0, 1 carry the high value of the template id, corners 2, 3 the low value
    high: set[int] = set()
    low: set[int] = set()
    for mid, _ in markers:
        corner, value = decode_marker(mid)
        (high if corner < 2 else low).add(value)
    # Templates in the same block of 250 ids share their top markers, so the same marker seen twice
    # means two sheets in the photo; align could pick either copy and misread silently.
    ids = [mid for mid, _ in markers]
    if len(ids) != len(set(ids)):
        # an uncut multi-up page repeats every marker once per copy
        if len(high) == len(low) == 1:
            t = templates.get(next(iter(high)) * MARKER_BLOCK + next(iter(low)))
            if t is not None and t.per_page > 1:
                raise _uncut(t)
        raise ScanError("markers disagree: the same marker appears twice (two sheets in the photo?)")
    if len(high) > 1 or len(low) > 1:
        raise ScanError(f"markers disagree: top markers say {sorted(high)}, bottom markers say {sorted(low)}")
    if not high or not low:
        raise ScanError(f"only {len(markers)} of 4 corner squares found; retake with all four corner squares in view")
    tid = high.pop() * MARKER_BLOCK + low.pop()
    if tid in templates:
        return templates[tid]
    hi, lo = divmod(tid, MARKER_BLOCK)
    if any(k // MARKER_BLOCK == hi for k in templates) and any(k % MARKER_BLOCK == lo for k in templates):
        # each pair matches a known template, but not the same one: two sheets in one photo
        raise ScanError(f"markers disagree: top markers match one known template, bottom markers another "
                        f"(combined template id {tid} is unknown)")
    raise ScanError(f"no known template found (marker template id seen: {tid})")


def marker_homography(t: Template, markers: list[tuple[int, np.ndarray]]
                      ) -> tuple[np.ndarray, list[tuple[int, np.ndarray]]]:
    """Photo px -> template px (PX_PER_MM) from the template's 4 markers, and the markers used.
    Needs all 4 markers: with 3, the far corner's perspective is guesswork and real video frames
    misread whole columns without a flag (ADR-0001)."""
    wanted = {mid: c for c, mid in t.marker_ids().items()}
    squares = t.marker_squares_mm()
    src, dst, used = [], [], []
    for mid, pts in markers:
        if mid in wanted and mid not in (m for m, _ in used):
            used.append((mid, pts))
            src.append(pts)
            dst.append(squares[wanted[mid]] * PX_PER_MM)
    if len(used) < 4:
        raise ScanError(f"only {len(used)} of 4 corner squares found; retake with all four corner squares in view")
    # least squares over all 16 corners: RANSAC's 0.5 mm inlier bound is under the corner noise of a small
    # frame, so it dropped a whole marker and extrapolated its corner mm off (ADR-0009, marker-fit refusals)
    H, _ = cv2.findHomography(np.concatenate(src), np.concatenate(dst), 0)
    if H is None:
        raise ScanError("could not compute alignment")
    return H, used


def marker_fit_mm(t: Template, markers: list[tuple[int, np.ndarray]], H: np.ndarray) -> float:
    """Largest distance in mm of the markers' 16 corners, mapped by H, from their template positions.
    The fit uses every corner, so a marker from another copy always shows."""
    wanted = {mid: c for c, mid in t.marker_ids().items()}
    squares = t.marker_squares_mm()
    src = np.concatenate([pts for _, pts in markers]).reshape(-1, 1, 2)
    dst = np.concatenate([squares[wanted[mid]] for mid, _ in markers])
    mapped = cv2.perspectiveTransform(src, H).reshape(-1, 2) / PX_PER_MM
    return float(np.linalg.norm(mapped - dst, axis=1).max())


def align(gray: np.ndarray, t: Template, markers: list[tuple[int, np.ndarray]], *,
          max_marker_fit_mm: float = MAX_MARKER_FIT_MM) -> tuple[np.ndarray, int, float | None]:
    """Warp the photo into template space at PX_PER_MM. Refuse markers that no flat single copy could show: an
    uncut page with some markers lost, or one bad corner, which the least-squares fit would spread over the page."""
    H, used = marker_homography(t, markers)
    fit = marker_fit_mm(t, used, H)
    if fit > max_marker_fit_mm:
        raise MarkerFit(f"the corner squares don't fit one sheet ({fit:.1f} mm off); "
                        "retake with all four corner squares in view")
    size = (int(round(t.width_mm * PX_PER_MM)), int(round(t.height_mm * PX_PER_MM)))
    aligned = cv2.warpPerspective(gray, H, size, flags=cv2.INTER_LINEAR, borderValue=255)
    return aligned, len(used), fit


# ---------------------------------------------------------------------------
# 3-5. lighting, local shift, fill scores
# ---------------------------------------------------------------------------

def darkness_map(aligned: np.ndarray, bubble_d_mm: float) -> np.ndarray:
    """0 = paper, 1 = black, independent of uneven lighting and shadows."""
    g = aligned.astype(np.float32)
    k = int(bubble_d_mm * 1.8 * PX_PER_MM) | 1
    background = cv2.morphologyEx(g, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_RECT, (k, k)))
    background = cv2.GaussianBlur(background, (0, 0), PX_PER_MM * 1.5)
    norm = np.clip(g / np.maximum(background, 1.0), 0.0, 1.0)
    return 1.0 - norm


def _ring_kernel(r_px: float) -> np.ndarray:
    """Zero-mean kernel that responds to a printed bubble outline of radius r_px: the ring against the paper just
    outside it. The inside weighs nothing: it is the student's, and a shaded row once outscored by any edge
    nearby snapped ~3 mm onto paper and read as a confident blank (ADR-0005, 2026-12-06)."""
    R = int(np.ceil(r_px + 0.8 * PX_PER_MM))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    rr = np.sqrt(xx**2 + yy**2)
    ring = np.abs(rr - r_px) <= 0.3 * PX_PER_MM
    outside = (rr > r_px + 0.3 * PX_PER_MM) & (rr <= R)
    k = np.zeros_like(rr, dtype=np.float32)
    k[ring] = 1.0
    k[outside] = -ring.sum() / outside.sum()
    return k


def _ring_response(dark: np.ndarray, t: Template) -> np.ndarray:
    return cv2.filter2D(dark, cv2.CV_32F, _ring_kernel(t.bubble_d_mm / 2 * PX_PER_MM))


def _best_shift(response: np.ndarray, points_px: np.ndarray, s: int) -> tuple[float, float]:
    """The (dx, dy) within +-s px that puts the printed outlines best on these bubble centres."""
    h, w = response.shape
    acc = np.zeros((2 * s + 1, 2 * s + 1), np.float32)
    for (x, y) in points_px:
        cx, cy = int(round(x)), int(round(y))
        if s <= cx < w - s and s <= cy < h - s:
            acc += response[cy - s : cy + s + 1, cx - s : cx + s + 1]
    iy, ix = np.unravel_index(np.argmax(acc), acc.shape)
    # only trust a shift that is clearly better than staying put
    if acc[iy, ix] > 1.15 * acc[s, s] + 1e-3:
        return (float(ix - s), float(iy - s))
    return (0.0, 0.0)


def local_shifts(dark: np.ndarray, t: Template) -> dict[str, tuple[float, float]]:
    """For each question, the small (dx, dy) in px that best matches the printed outlines."""
    response = _ring_response(dark, t)
    s = int(round(SEARCH_MM * PX_PER_MM))
    return {q.id: _best_shift(response, q.centers.reshape(-1, 2) * PX_PER_MM, s) for q in t.questions}


GRID_REACH_MM = 1.0  # under half the bubble pitch, so a line of a grid cannot take the next digit's outlines


def fit_grids(dark: np.ndarray, t: Template, shifts: dict[str, tuple[float, float]]) -> Template:
    """A code grid is too tall and wide for one shift on a curled page: search each of its rows, then each of its
    columns where the rows put them, around the grid's shift, and move those bubble centres (ADR-0005, 2026-12-08)."""
    response = _ring_response(dark, t)
    s = int(round(GRID_REACH_MM * PX_PER_MM))

    def fit(q):
        if q.read_rule != "digit_columns" or min(q.shape) < 2:
            return q
        at = q.centers * PX_PER_MM + shifts[q.id]
        rows = np.array([_best_shift(response, line, s) for line in at])
        # on the row-fitted centres: a residual of the whole grid is counted once
        cols = np.array([_best_shift(response, line, s) for line in (at + rows[:, None]).swapaxes(0, 1)])
        return replace(q, centers=q.centers + (rows[:, None] + cols[None, :]) / PX_PER_MM)

    return replace(t, questions=[fit(q) for q in t.questions])


CORE = 0.6   # fill scores sample this share of the radius: the printed outline stays out
RING = 0.9   # ring scores sample CORE..RING of the radius: a circle drawn inside the outline (ADR-0005, 2026-12-07)


def fill_scores(dark: np.ndarray, t: Template, shifts: dict[str, tuple[float, float]],
                stat=np.mean, ring: bool = False) -> dict[str, np.ndarray]:
    """Mean darkness inside each bubble, ignoring the printed outline (or another stat of those pixels).
    With `ring`, of the band between that inside and the outline instead."""
    inner = t.bubble_d_mm / 2 * (RING if ring else CORE) * PX_PER_MM
    R = int(np.ceil(inner))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    mask = (xx**2 + yy**2) <= inner**2
    if ring:
        mask &= (xx**2 + yy**2) > (t.bubble_d_mm / 2 * CORE * PX_PER_MM) ** 2
    h, w = dark.shape
    out = {}
    for q in t.questions:
        dx, dy = shifts.get(q.id, (0.0, 0.0))
        rows, cols = q.shape
        scores = np.zeros((rows, cols))
        for r in range(rows):
            for c in range(cols):
                x, y = q.centers[r, c] * PX_PER_MM
                cx, cy = int(round(x + dx)), int(round(y + dy))
                if R <= cx < w - R and R <= cy < h - R:
                    scores[r, c] = float(stat(dark[cy - R : cy + R + 1, cx - R : cx + R + 1][mask]))
        out[q.id] = scores
    return out


SECTORS = 12          # sector_scores splits a band round each bubble into this many
OUTSIDE = (1.13, 1.42)  # band just outside the printed outline, in radii: clear of it and of the next bubble (6 mm on)
OPEN = 3              # a loop round the outside darkens all but at most this many sectors of that band
CROSS = (0.25, 0.6)   # band inside the bubble, in radii, whose sectors tell lines from shading (`solid_marks`)


def sector_scores(dark: np.ndarray, t: Template, shifts: dict[str, tuple[float, float]],
                  band: tuple[float, float]) -> dict[str, np.ndarray]:
    """Mean darkness of each of SECTORS sectors of a band round each bubble (radii `band`), sorted: lightest first.
    Shading or a drawn loop darkens every sector; a tick, an X, a label or a neighbour's mark only some
    (ADR-0005, 2026-12-07)."""
    rb = t.bubble_d_mm / 2 * PX_PER_MM
    R = int(np.ceil(band[1] * rb))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    rr = np.sqrt(xx**2 + yy**2)
    mask = (rr > band[0] * rb) & (rr <= band[1] * rb)
    sector = ((np.arctan2(yy, xx) + np.pi) / (2 * np.pi) * SECTORS).astype(int)[mask] % SECTORS
    n = np.bincount(sector, minlength=SECTORS)
    h, w = dark.shape
    out = {}
    for q in t.questions:
        dx, dy = shifts.get(q.id, (0.0, 0.0))
        scores = np.zeros((*q.shape, SECTORS))
        for r in range(q.shape[0]):
            for c in range(q.shape[1]):
                x, y = q.centers[r, c] * PX_PER_MM
                cx, cy = int(round(x + dx)), int(round(y + dy))
                if R <= cx < w - R and R <= cy < h - R:
                    px = dark[cy - R : cy + R + 1, cx - R : cx + R + 1][mask]
                    scores[r, c] = np.sort(np.bincount(sector, px, SECTORS) / n)
        out[q.id] = scores
    return out


MAX_FLAGGED_FRACTION = 0.4  # above this share of photo-problem flags, ask for a retake (normal sheets: <= 0.22)
MIN_RETAKE_FLAGS = 5        # never blame the photo for fewer unclear marks than this (small quizzes)
PHOTO_REASONS = ("ambiguous", "low_contrast")  # flags a better photo could fix; double marks etc. are on the paper


def needs_retake(flags: list[Flag], n_questions: int) -> bool:
    n = len({f.question_id for f in flags if f.reason in PHOTO_REASONS})
    return n >= MIN_RETAKE_FLAGS and n > MAX_FLAGGED_FRACTION * n_questions


FAR_SHIFT_MM = 2.0          # a local shift this large is close to half the bubble spacing: it may have snapped
MAX_FAR_FRACTION = 0.1      # to the neighbouring bubble; this share of such questions means a bent or blurred page


def misaligned(shifts: dict[str, tuple[float, float]]) -> bool:
    """The page doesn't fit the template well enough to trust any reading (ADR-0005)."""
    far = sum(max(abs(dx), abs(dy)) >= FAR_SHIFT_MM * PX_PER_MM for dx, dy in shifts.values())
    return far >= MAX_FAR_FRACTION * max(len(shifts), 1)
LOW_CONTRAST = 0.4   # outlines this faint relative to the sheet: glare or overexposure, flag the question
MAX_BOOST = 2.5      # never scale a question's fill scores up by more than this


def outline_contrast(dark: np.ndarray, t: Template, shifts: dict[str, tuple[float, float]]) -> dict[str, float]:
    """Darkness of each question's printed outlines relative to the sheet's typical outline.

    Every bubble outline is printed in the same black ink, so it is a local reference: glare or
    overexposure that adds light on top of the paper makes outlines (and marks) lighter. ~1.0 is normal.
    """
    r = t.bubble_d_mm / 2 * PX_PER_MM
    R = int(np.ceil(r + 0.4 * PX_PER_MM))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    ring = np.abs(np.sqrt(xx**2 + yy**2) - r) <= 0.25 * PX_PER_MM
    h, w = dark.shape
    raw = {}
    for q in t.questions:
        dx, dy = shifts.get(q.id, (0.0, 0.0))
        vals = []
        for (x, y) in q.centers.reshape(-1, 2) * PX_PER_MM:
            cx, cy = int(round(x + dx)), int(round(y + dy))
            if R <= cx < w - R and R <= cy < h - R:
                vals.append(float(dark[cy - R : cy + R + 1, cx - R : cx + R + 1][ring].mean()))
        raw[q.id] = float(np.median(vals)) if vals else 0.0
    typical = float(np.median(list(raw.values()))) or 1e-6
    return {qid: v / typical for qid, v in raw.items()}


CLIP_LEVELS = 3     # levels under the clipped plateau that still count as clipped (JPEG noise)
OVERSHOOT = 6       # JPEG overshoot can put the photo's brightest value this far above the clipped plateau
MAX_CLIPPED = 0.2   # share of a question's bubble-inside pixels that may sit there before it is flagged
WHITE_MARGIN = 0.9  # paper outside the questions this clipped, with black markers: white all over, not glare
BLACK_INK = 40      # markers' darkest tenth at or below this grey: no light was added on top of the ink
MID_TONE = 180      # bubble outlines' median ring grey at or below this: no exposure gain lifted mid-tones to the clip


def brightest_channel(image: np.ndarray) -> np.ndarray:
    """Per pixel, the brightest colour channel: a clipped highlight pins at least one channel at the sensor's
    ceiling whatever the white balance does to the others (grey: the image itself)."""
    return image.max(axis=2) if image.ndim == 3 else image


def plateau(bright: np.ndarray) -> int:
    """The clipped level: the most common of the photo's top OVERSHOOT + 1 values. A blown highlight piles up
    at one level; JPEG overshoot scatters a few pixels above it (grey of a tinted photo: plateau 250, max 255)."""
    top = int(bright.max())
    lo = max(top - OVERSHOOT, 0)
    return lo + int(np.argmax(np.bincount(bright.ravel(), minlength=256)[lo : top + 1]))


def white_sheet(bright: np.ndarray, ceiling: int, t: Template) -> bool:
    """Paper at the ceiling all over with black markers (a scan, a clean render): marks keep their darkness, so
    the ceiling is not a glare highlight. Glare over the whole sheet lifts the markers; a spot leaves margins;
    overexposure (a gain: black stays black) lifts the outlines' grey edges toward the clip."""
    P = PX_PER_MM
    inks = []
    paper = np.ones(bright.shape, bool)
    for sq in t.marker_squares_mm().values():
        (x0, y0), (x1, y1) = (sq.min(0) * P).astype(int), (sq.max(0) * P).astype(int)
        inks.append(np.percentile(bright[y0:y1, x0:x1], 10))
        (x0, y0), (x1, y1) = (sq.min(0) * P - 5).astype(int), (sq.max(0) * P + 5).astype(int)
        paper[max(y0, 0):y1, max(x0, 0):x1] = False
    r = t.bubble_d_mm * P
    for q in t.questions:
        pts = q.centers.reshape(-1, 2) * P
        (x0, y0), (x1, y1) = (pts.min(0) - r).astype(int), (pts.max(0) + r).astype(int)
        paper[max(y0, 0):y1, max(x0, 0):x1] = False
    rb = t.bubble_d_mm / 2 * P
    R = int(np.ceil(rb + 0.4 * P))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    ring = np.abs(np.sqrt(xx**2 + yy**2) - rb) <= 0.25 * P
    tones = [float(bright[cy - R : cy + R + 1, cx - R : cx + R + 1][ring].mean())
             for q in t.questions for cx, cy in (q.centers.reshape(-1, 2) * P).astype(int)]
    if float(np.median(tones)) > MID_TONE:
        return False
    return float(np.median(inks)) <= BLACK_INK and float((bright[paper] >= ceiling - CLIP_LEVELS).mean()) >= WHITE_MARGIN


def clipped(bright: np.ndarray, ceiling: int, t: Template, shifts: dict[str, tuple[float, float]]) -> dict[str, bool]:
    """Questions on a highlight blown to the photo's ceiling: a faint mark there is clipped to paper white
    while the black outlines keep their contrast (ADR-0005). `bright` is the aligned brightest channel and
    `ceiling` its clipped plateau (`plateau`): a warm white balance lowers the blue plateau, not the red."""
    if white_sheet(bright, ceiling, t):
        return {q.id: False for q in t.questions}
    share = fill_scores(bright, t, shifts, stat=lambda px: (px >= ceiling - CLIP_LEVELS).mean())
    return {qid: float(s.sum()) / s.size > MAX_CLIPPED for qid, s in share.items()}


WASHED_INK = 0.65  # printed black lighter than this (photocopy, overexposure): a blank can't be trusted (ADR-0005)


def marker_ink(dark: np.ndarray, t: Template) -> float:
    """Darkness of the sheet's printed black: median over the 4 markers of the darkest tenth (90th percentile of the
    darkness map) inside each square, whatever its bit pattern. A photocopy lightens its toner and drops faint pencil
    grey to paper with it (0.39-0.52 on the frames that did). Dim window light and overexposure lower it too: printed
    half sheets measure median 0.68, p5 0.55, 38% under WASHED_INK (ADR-0005, 2026-12-05), so those get the flags too."""
    P = PX_PER_MM
    inks = []
    for sq in t.marker_squares_mm().values():
        (x0, y0), (x1, y1) = (sq.min(0) * P).astype(int), (sq.max(0) * P).astype(int)
        inks.append(float(np.percentile(dark[y0:y1, x0:x1], 90)))
    return float(np.median(inks))


def blank(value: Any) -> bool:
    """The read left (part of) the answer empty."""
    return value is None or value == "" or value == [] or (isinstance(value, list) and None in value)


def compensate_contrast(scores: dict[str, np.ndarray], contrast: dict[str, float]) -> dict[str, np.ndarray]:
    """Scale up fill scores where outlines show lost contrast. Only ever boosts, so it cannot hide a mark."""
    return {qid: s * float(np.clip(1.0 / max(contrast[qid], 1e-6), 1.0, MAX_BOOST)) for qid, s in scores.items()}


def quarter(px: np.ndarray) -> float:
    """The darkness a quarter of a bubble's inside stays under (fill_scores stat)."""
    return float(np.percentile(px, 25))


def top(px: np.ndarray) -> float:
    """The darkness a tenth of a bubble's inside reaches: the ink's own (fill_scores stat)."""
    return float(np.percentile(px, 90))


STROKE = 0.55  # a quarter of the inside under this share of the ink's own darkness: lines with paper between
TICK = 0.35   # the lightest sector of the inside (`CROSS`) under this share of the darkest: ink on one side only


def solid_marks(scores: dict[str, np.ndarray], quarters: dict[str, np.ndarray], tops: dict[str, np.ndarray],
                sectors: dict[str, np.ndarray], th: Thresholds) -> dict[str, np.ndarray]:
    """A bubble that scores as a mark while a quarter of its inside is still paper is a line or a tick through it,
    not a shaded mark: score it unsure, so it is flagged, never read. Real marks keep that quarter above `low`
    (corpora, 2026-12-06: lowest 0.08 of the low-high gap); a pen line through a blank drops far under it. A wide
    pen's X or tick can darken that quarter too, but leaves it far lighter than its own ink (`tops`), or a sector of
    the inside nearly paper (`sectors`, CROSS): the same (ADR-0005, 2026-12-07)."""
    unsure = (th.low + th.high) / 2
    return {qid: np.where((s >= th.high) & ((quarters[qid] < th.low) | (quarters[qid] < STROKE * tops[qid])
                                            | (sectors[qid][..., 0] < TICK * sectors[qid][..., -1])), unsure, s)
            for qid, s in scores.items()}


CIRCLED = 0.2  # a ring this share of the sheet's empty-to-mark gap darker than an empty bubble's: a circle, not paper
CIRCLED_OUT = 0.25  # the same for the band outside the outline (`sector_scores`, OUTSIDE, OPEN)


def circled(scores: dict[str, np.ndarray], rings: dict[str, np.ndarray], th: Thresholds,
            outsides: dict[str, np.ndarray] | None = None) -> dict[str, list]:
    """Cells left blank in the middle (under `low`) whose band towards the outline is dark: circled, or shaded
    around a white middle; or with a loop drawn round the outside of the outline. The middle alone reads a sure
    blank, so they are flagged (ADR-0005, 2026-12-07). The printed outline's bleed into the band is the same on
    every empty bubble, so the sheet's empties set the base."""
    gap = th.filled - th.empty

    def dark(bands, share):
        empty = np.concatenate([b[s < th.low] for s, b in zip(scores.values(), bands.values())])
        bar = (float(np.median(empty)) if empty.size else 0.0) + share * gap
        return {qid: (s < th.low) & (bands[qid] >= bar) for qid, s in scores.items()}

    inside = dark(rings, CIRCLED)
    out = dark(outsides, CIRCLED_OUT) if outsides is not None else inside
    return {qid: [tuple(map(int, rc)) for rc in np.argwhere(inside[qid] | out[qid])] for qid in scores}


# ---------------------------------------------------------------------------
# 6. per-sheet thresholds
# ---------------------------------------------------------------------------

def sheet_thresholds(all_scores: np.ndarray) -> Thresholds:
    s = np.sort(np.asarray(all_scores, dtype=np.float64))
    empty, filled = float(np.median(s)), float(np.median(s)) + 0.6
    if len(s) >= 2:
        # 1-D Otsu: split that maximises between-class variance
        best, split = -1.0, None
        csum = np.cumsum(s)
        n = len(s)
        for i in range(1, n):
            w0, w1 = i / n, (n - i) / n
            m0 = csum[i - 1] / i
            m1 = (csum[-1] - csum[i - 1]) / (n - i)
            var = w0 * w1 * (m1 - m0) ** 2
            if var > best:
                best, split = var, (m0, m1)
        if split and split[1] - split[0] >= 0.2:
            # the "empty" cluster is the bulk of the sheet: use its median, robust to faint marks
            lower = s[s < (split[0] + split[1]) / 2]
            empty, filled = float(np.median(lower)), float(split[1])
    gap = filled - empty
    return Thresholds(
        empty=empty,
        filled=filled,
        ghost=max(empty + 0.15 * gap, 0.08),
        low=max(empty + 0.35 * gap, 0.15),
        high=max(empty + 0.65 * gap, 0.25),
    )


# ---------------------------------------------------------------------------
# 7. read rules
# ---------------------------------------------------------------------------

def _read_row(scores: np.ndarray, th: Thresholds):
    """Read one row where exactly one mark is expected.

    Returns (col | None, flag reason | None, cells involved, suggested col | None).
    """
    filled = [c for c, v in enumerate(scores) if v >= th.high]
    unsure = [c for c, v in enumerate(scores) if th.low <= v < th.high]
    ghosts = [c for c, v in enumerate(scores) if th.ghost <= v < th.low]
    if len(filled) >= 2:
        return None, "multiple", filled + unsure, None
    if len(filled) == 1:
        if unsure or ghosts:
            return None, "erased", filled + unsure + ghosts, filled[0]
        return filled[0], None, [], None
    if unsure:
        best = max(unsure, key=lambda c: scores[c])
        return None, "ambiguous", unsure, best
    if ghosts:  # faint shading with no clear mark: not a confident blank, so flag it (ADR-0005)
        best = max(ghosts, key=lambda c: scores[c])
        return None, "ambiguous", ghosts, best
    return None, None, [], None  # blank


def read_question(q, scores: np.ndarray, th: Thresholds) -> tuple[Any, list[Flag]]:
    flags: list[Flag] = []
    rows, cols = scores.shape

    if q.read_rule == "single":
        values = []
        for r in range(rows):
            col, reason, cells, sugg = _read_row(scores[r], th)
            values.append(q.col_labels[col] if col is not None else None)
            if reason:
                flags.append(Flag(q.id, reason, [(r, c) for c in cells],
                                  q.col_labels[sugg] if sugg is not None else None))
            elif col is None and q.required:
                flags.append(Flag(q.id, "blank", []))
        if rows == 1:
            # merge per-row suggestions into the question's suggestion
            return values[0], flags
        for f in flags:  # a matrix suggestion is the whole row list with the guess filled in
            if f.reason != "blank" and f.cells:
                r = f.cells[0][0]
                guess = list(values)
                guess[r] = f.suggestion
                f.suggestion = guess
        return values, flags

    if q.read_rule == "multi":
        row = scores[0]
        chosen = [q.col_labels[c] for c, v in enumerate(row) if v >= th.high]
        # a ghost too, as in a one-per-row question: a mark under glare can sink to a trace (ADR-0005, 2026-12-06)
        unsure = [c for c, v in enumerate(row) if th.ghost <= v < th.high]
        if unsure:
            flags.append(Flag(q.id, "ambiguous", [(0, c) for c in unsure], chosen))
            return None, flags
        if not chosen and q.required:
            flags.append(Flag(q.id, "blank", []))
        return chosen, flags

    if q.read_rule == "digit_columns":
        chars, sugg, cells, reasons = [], [], [], []
        for c in range(cols):
            r, reason, cs, s = _read_row(scores[:, c], th)
            if reason:
                reasons.append(reason)
                cells += [(rr, c) for rr in cs]
                chars.append("?")
                sugg.append(q.row_labels[s] if s is not None else "?")
            elif r is None:
                chars.append(" ")
                sugg.append(" ")
            else:
                chars.append(q.row_labels[r])
                sugg.append(q.row_labels[r])
        value = "".join(chars).strip()
        # a gap between digits ("12 4") is suspicious
        if not reasons and " " in value:
            reasons.append("ambiguous")
            cells += [(0, c) for c, ch in enumerate(chars) if ch == " "]
        if reasons:
            reason = "multiple" if "multiple" in reasons else reasons[0]
            flags.append(Flag(q.id, reason, cells, "".join(sugg).strip()))
            return None, flags
        if not value and q.required:
            flags.append(Flag(q.id, "blank", []))
        return value, flags

    if q.read_rule == "ranking":
        positions: dict[str, int | None] = {}
        for r in range(rows):
            col, reason, cells, sugg = _read_row(scores[r], th)
            if reason:
                flags.append(Flag(q.id, reason, [(r, c) for c in cells]))
            positions[q.row_labels[r]] = col if col is not None else sugg
        if flags:
            return None, flags
        used = [p for p in positions.values() if p is not None]
        if not used:
            if q.required:
                flags.append(Flag(q.id, "blank", []))
            return None, flags
        if len(used) != rows or len(set(used)) != len(used):
            dup = [(r, positions[q.row_labels[r]]) for r in range(rows) if positions[q.row_labels[r]] is not None]
            flags.append(Flag(q.id, "invalid_rank", dup))
            return None, flags
        order = sorted(positions, key=lambda item: positions[item])
        return order, flags

    raise ValueError(f"unknown read rule {q.read_rule!r}")


# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------

def scan(image: np.ndarray, templates: Template | Mapping[int, Template], keep_aligned: bool = False, *,
         max_marker_fit_mm: float = MAX_MARKER_FIT_MM) -> ScanResult:
    if isinstance(templates, Template):
        templates = {templates.id: templates}
    gray = _to_gray(image)
    markers = detect_markers(gray)
    if not markers:
        raise ScanError("no markers found: is the whole sheet in the photo?")
    t = identify_template(markers, templates)
    aligned, n_found, fit = align(gray, t, markers, max_marker_fit_mm=max_marker_fit_mm)
    dark = darkness_map(aligned, t.bubble_d_mm)
    shifts = local_shifts(dark, t)
    if misaligned(shifts):
        raise ScanError("the sheet doesn't line up (bent page or a blurry photo): "
                        "flatten the sheet, hold the phone still and retake it")
    flat, t = t, fit_grids(dark, t, shifts)  # `flat`: the template as printed
    contrast = outline_contrast(dark, t, shifts)
    bright = brightest_channel(image)
    blown = clipped(align(bright, t, markers, max_marker_fit_mm=max_marker_fit_mm)[0], plateau(bright), t, shifts)
    raw = compensate_contrast(fill_scores(dark, t, shifts), contrast)
    th = sheet_thresholds(np.concatenate([s.ravel() for s in raw.values()]))
    scores = solid_marks(raw, compensate_contrast(fill_scores(dark, t, shifts, stat=quarter), contrast),
                         compensate_contrast(fill_scores(dark, t, shifts, stat=top), contrast),
                         sector_scores(dark, t, shifts, CROSS), th)
    # a far shift is the search's guess (it can snap onto paper): a read that depends on it is not sure
    far = {q.id for q, q0 in zip(t.questions, flat.questions)
           if np.abs((q.centers - q0.centers) * PX_PER_MM + shifts[q.id]).max() >= FAR_SHIFT_MM * PX_PER_MM}
    if far:
        plain = solid_marks(compensate_contrast(fill_scores(dark, flat, {}), contrast),
                            compensate_contrast(fill_scores(dark, flat, {}, stat=quarter), contrast),
                            compensate_contrast(fill_scores(dark, flat, {}, stat=top), contrast),
                            sector_scores(dark, flat, {}, CROSS), th)
    washed = marker_ink(dark, t) < WASHED_INK
    rings = compensate_contrast(fill_scores(dark, t, shifts, ring=True), contrast)
    circles = circled(scores, rings, th,
                      compensate_contrast({qid: v[..., OPEN] for qid, v in
                                           sector_scores(dark, t, shifts, OUTSIDE).items()}, contrast))

    responses, flags = {}, []
    for q in t.questions:
        value, fl = read_question(q, scores[q.id], th)
        responses[q.id] = value
        lines = [tuple(map(int, rc)) for rc in np.argwhere(scores[q.id] != raw[q.id])]
        if lines and all(set(f.cells) <= set(lines) for f in fl):  # only the lines are unsure: say what they are
            # ink round a lighter middle is a circle or a donut; an X, a tick or a line darkens the middle most
            reason = "circled" if all(rings[q.id][rc] >= raw[q.id][rc] for rc in lines) else "stroke"
            fl = [Flag(q.id, reason, lines, read_question(q, np.where(scores[q.id] != raw[q.id], 0.0,
                                                                      scores[q.id]), th)[0])]
        if not fl and circles[q.id]:  # the middle reads blank, the ring doesn't: not a sure blank
            fl = [Flag(q.id, "circled", circles[q.id], value)]
        if not fl and q.id in far:
            in_place, in_place_fl = read_question(q, plain[q.id], th)
            if in_place_fl or in_place != value:  # an unsure row in place reads None, like a snapped blank
                fl = [Flag(q.id, "ambiguous", [], value)]
        if (contrast[q.id] < LOW_CONTRAST or blown[q.id]) and not fl:
            fl = [Flag(q.id, "low_contrast", [], value)]
        if washed and not fl and blank(value):  # a faint mark may have washed out with the ink: not a sure blank
            fl = [Flag(q.id, "faded", [])]
        flags += fl
    # When most of the sheet is unclear, a mark lost entirely (e.g. clipped by glare) looks like a
    # confident blank; refuse the photo instead of returning results (ADR-0005).
    if needs_retake(flags, len(t.questions)):
        raise ScanError("photo too unclear to read reliably (most marks unclear): "
                        "retake it with even light and the sheet filling the frame")
    return ScanResult(t.id, responses, flags, scores, th, n_found,
                      aligned if keep_aligned else None, shifts, fit)


def crop_name(result: ScanResult, t: Template) -> np.ndarray | None:
    """Grayscale crop of the name field from the aligned sheet, at PX_PER_MM."""
    if t.name_box is None:
        return None
    if result.aligned is None:
        raise ValueError("scan with keep_aligned=True to crop the name field")
    b = t.name_box
    x0, y0 = int(round(b.x * PX_PER_MM)), int(round(b.y * PX_PER_MM))
    return result.aligned[y0:y0 + int(round(b.h * PX_PER_MM)), x0:x0 + int(round(b.w * PX_PER_MM))].copy()


def debug_overlay(result: ScanResult, t: Template) -> np.ndarray:
    """Colour image of the aligned sheet: green = mark, orange = uncertain, red box = flagged."""
    if result.aligned is None:
        raise ValueError("scan with keep_aligned=True to draw an overlay")
    img = cv2.cvtColor(result.aligned, cv2.COLOR_GRAY2BGR)
    th = result.thresholds
    r = int(t.bubble_d_mm / 2 * PX_PER_MM)
    flagged = result.flagged()
    for q in t.questions:
        dx, dy = result.shifts.get(q.id, (0, 0))
        sc = result.fill_scores[q.id]
        for (rr, cc), v in np.ndenumerate(sc):
            x, y = q.centers[rr, cc] * PX_PER_MM
            p = (int(round(x + dx)), int(round(y + dy)))
            if v >= th.high:
                cv2.circle(img, p, r + 2, (0, 170, 0), 2)
            elif v >= th.low:
                cv2.circle(img, p, r + 2, (0, 140, 255), 2)
            elif v >= th.ghost:
                cv2.circle(img, p, r + 2, (200, 160, 0), 1)
        if q.id in flagged:
            pts = q.centers.reshape(-1, 2) * PX_PER_MM
            (x0, y0), (x1, y1) = pts.min(0) - r - 6, pts.max(0) + r + 6
            cv2.rectangle(img, (int(x0), int(y0)), (int(x1), int(y1)), (0, 0, 230), 2)
    return img
