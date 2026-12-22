"""The scan pipeline: photo -> responses and flags.

1. detect markers            (ADR-0001)
2. alignment into template space via a homography
3. flatten lighting           (divide by a background estimate)
4. page field                 (where each printed bubble really is: absorbs paper curl)
5. fill score per bubble
6. per-sheet thresholds       (ADR-0005)
7. read rules -> responses and flags (ADR-0004)
"""

from __future__ import annotations

from functools import lru_cache
from dataclasses import dataclass, field, replace
from typing import Any, Mapping

import cv2
import numpy as np

from .render import aruco_dictionary, render
from .template import MARKER_BLOCK, Template, decode_marker

PX_PER_MM = 8.0          # resolution of template space after alignment
DETECT_MAX_SIDE = 2400   # photos are downscaled to this for marker detection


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
    key_sheet: bool = False  # a printed key sheet: no Student ID on it, so none in the responses

    def flagged(self) -> set[str]:
        return {f.question_id for f in self.flags}

    def to_dict(self) -> dict:
        t = self.thresholds
        return {
            "template_id": self.template_id,
            "responses": self.responses,
            "flags": [f.to_dict() for f in self.flags],
            "markers_found": self.markers_found,
            **({"key_sheet": True} if self.key_sheet else {}),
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
    params.perspectiveRemovePixelPerCell = 8  # default 4: a square about 14 px wide on a preview frame often fails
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


LOCATE_SEARCH_MM = 15.0  # a held, curled sheet puts the 4th square up to 10 mm from where three predict it
LOCATE_PAD_MM = 3.0      # quiet zone matched with the square
LOCATE_MIN_NCC = 0.6
LOCATE_MIN_MARGIN = 0.15  # over any other spot 3 mm or more away
# The peak above is mostly the dark square on white paper; the 5x5 bits say whose it is. Measured: real located
# photos own 0.81 and 0.89, a solid patch 0, a clear render of another id up to 0.78.
LOCATE_MIN_BITS_NCC = 0.8
LOCATE_MIN_BITS_MARGIN = 0.15  # own id over the best of the other 999


def _unit(v: np.ndarray) -> np.ndarray:
    v = v.astype(np.float32).ravel()
    v = v - v.mean()
    n = float(np.linalg.norm(v))
    return v / n if n > 1e-3 else v * 0


@lru_cache(maxsize=2)
def _bits_bank(side: int, ppm: float) -> np.ndarray:
    """The inner 5x5 cells of every marker in the dictionary, as printed and blurred 0.5 mm, one unit row each."""
    cell, d = round(side / 7), aruco_dictionary()  # the black border is one cell of 7
    return np.stack([_unit(cv2.GaussianBlur(cv2.aruco.generateImageMarker(d, i, side).astype(np.float32), (0, 0),
                                            0.5 * ppm)[cell : side - cell, cell : side - cell]) for i in range(1000)])


def bits_scores(seen: np.ndarray, marker_id: int, side: int, ppm: float) -> tuple[float, float]:
    """(correlation of the seen inner cells with their own id, best correlation with any other id)."""
    scores = _bits_bank(side, ppm) @ _unit(seen)
    own = float(scores[marker_id])
    scores[marker_id] = -1
    return own, float(scores.max())


def locate_fourth(gray: np.ndarray, markers: list[tuple[int, np.ndarray]], templates: Mapping[int, Template],
                  ppm: float = PX_PER_MM) -> list[tuple[int, np.ndarray]]:
    """With exactly 3 markers decoded and naming one template, find the 4th by its known printed pattern (motion
    blur stops the decoder long before it hides the square) and add it; otherwise return the markers as they are.
    It is found, not guessed: only a clear match counts, and the fit check and page field judge it as usual."""
    if len(markers) != 3:
        return markers
    try:
        t = identify_template(markers, templates)
    except ScanError:
        return markers
    wanted = {mid: c for c, mid in t.marker_ids().items()}
    missing = [c for mid, c in wanted.items() if mid not in {m for m, _ in markers}]
    if len(missing) != 1:
        return markers
    squares = t.marker_squares_mm()
    H, _ = cv2.findHomography(np.concatenate([squares[wanted[m]] * ppm for m, _ in markers]),
                              np.concatenate([p for _, p in markers]), 0)  # template px -> photo px
    if H is None:
        return markers
    sq = squares[missing[0]]
    (x0, y0), (x1, y1) = sq.min(0) - LOCATE_PAD_MM, sq.max(0) + LOCATE_PAD_MM
    wx, wy = int((x0 - LOCATE_SEARCH_MM) * ppm), int((y0 - LOCATE_SEARCH_MM) * ppm)
    size = (int((x1 + LOCATE_SEARCH_MM) * ppm) - wx, int((y1 + LOCATE_SEARCH_MM) * ppm) - wy)
    shift = np.array([[1, 0, wx], [0, 1, wy], [0, 0, 1]], np.float64)
    window = cv2.warpPerspective(gray, H @ shift, size, flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP, borderValue=0)
    left, top = int(x0 * ppm), int(y0 * ppm)
    printed = _blank(t, ppm)[top : int(y1 * ppm), left : int(x1 * ppm)]
    printed = cv2.GaussianBlur(printed.astype(np.float32), (0, 0), 0.5 * ppm)
    r = cv2.matchTemplate(window.astype(np.float32), printed, cv2.TM_CCOEFF_NORMED)
    iy, ix = np.unravel_index(np.argmax(r), r.shape)
    best = float(r[iy, ix])
    others = r.copy()
    k = int(3 * ppm)
    others[max(iy - k, 0) : iy + k + 1, max(ix - k, 0) : ix + k + 1] = -1
    on_edge = min(ix, iy, r.shape[1] - 1 - ix, r.shape[0] - 1 - iy) < 2  # the square may lie beyond the window
    if best < LOCATE_MIN_NCC or best - float(others.max()) < LOCATE_MIN_MARGIN or on_edge:
        return markers
    side = round(t.marker_size_mm * ppm)
    cell = round(side / 7)
    bx, by = (round(v * ppm) - o + cell for v, o in zip(sq[0], (left, top)))
    n = side - 2 * cell
    own, other = bits_scores(window[iy + by : iy + by + n, ix + bx : ix + bx + n], t.marker_ids()[missing[0]], side, ppm)
    if own < LOCATE_MIN_BITS_NCC or own - other < LOCATE_MIN_BITS_MARGIN:
        return markers
    moved = np.array([ix - (int(x0 * ppm) - wx), iy - (int(y0 * ppm) - wy)])  # template px off its predicted place
    corners = cv2.perspectiveTransform((sq * ppm + moved).reshape(-1, 1, 2), H).reshape(4, 2)
    return [*markers, (t.marker_ids()[missing[0]], corners)]


def marker_homography(t: Template, markers: list[tuple[int, np.ndarray]], ppm: float = PX_PER_MM
                      ) -> tuple[np.ndarray, list[tuple[int, np.ndarray]]]:
    """Photo px -> template px (ppm) from the template's 4 markers, and the markers used.
    Needs all 4 markers: with 3, the far corner's perspective is guesswork and real video frames
    misread whole columns without a flag (ADR-0001); `locate_fourth` finds a 4th that did not decode."""
    wanted = {mid: c for c, mid in t.marker_ids().items()}
    squares = t.marker_squares_mm()
    src, dst, used = [], [], []
    for mid, pts in markers:
        if mid in wanted and mid not in (m for m, _ in used):
            used.append((mid, pts))
            src.append(pts)
            dst.append(squares[wanted[mid]] * ppm)
    if len(used) < 4:
        raise ScanError(f"only {len(used)} of 4 corner squares found; retake with all four corner squares in view")
    # least squares over all 16 corners: RANSAC's 0.5 mm inlier bound is under the corner noise of a small
    # frame, so it dropped a whole marker and extrapolated its corner mm off (ADR-0009, marker-fit refusals)
    H, _ = cv2.findHomography(np.concatenate(src), np.concatenate(dst), 0)
    if H is None:
        raise ScanError("could not compute alignment")
    return H, used


def marker_fit_mm(t: Template, markers: list[tuple[int, np.ndarray]], H: np.ndarray, ppm: float = PX_PER_MM) -> float:
    """Largest distance in mm of the markers' 16 corners, mapped by H, from their template positions.
    The fit uses every corner, so a marker from another copy always shows."""
    wanted = {mid: c for c, mid in t.marker_ids().items()}
    squares = t.marker_squares_mm()
    src = np.concatenate([pts for _, pts in markers]).reshape(-1, 1, 2)
    dst = np.concatenate([squares[wanted[mid]] for mid, _ in markers])
    mapped = cv2.perspectiveTransform(src, H).reshape(-1, 2) / ppm
    return float(np.linalg.norm(mapped - dst, axis=1).max())


def align(gray: np.ndarray, t: Template, markers: list[tuple[int, np.ndarray]], *,
          max_marker_fit_mm: float = MAX_MARKER_FIT_MM,
          ppm: float = PX_PER_MM) -> tuple[np.ndarray, int, float | None]:
    """Warp the photo into template space at ppm. Refuse markers that no flat single copy could show: an
    uncut page with some markers lost, or one bad corner, which the least-squares fit would spread over the page."""
    H, used = marker_homography(t, markers, ppm)
    fit = marker_fit_mm(t, used, H, ppm)
    if fit > max_marker_fit_mm:
        raise MarkerFit(f"the corner squares don't fit one sheet ({fit:.1f} mm off); "
                        "retake with all four corner squares in view")
    size = (int(round(t.width_mm * ppm)), int(round(t.height_mm * ppm)))
    aligned = cv2.warpPerspective(gray, H, size, flags=cv2.INTER_LINEAR, borderValue=255)
    return aligned, len(used), fit


# ---------------------------------------------------------------------------
# 3-5. lighting, page field, fill scores
# ---------------------------------------------------------------------------

def darkness_map(aligned: np.ndarray, bubble_d_mm: float, ppm: float = PX_PER_MM) -> np.ndarray:
    """0 = paper, 1 = black, independent of uneven lighting and shadows."""
    g = aligned.astype(np.float32)
    k = int(bubble_d_mm * 1.8 * ppm) | 1
    background = cv2.morphologyEx(g, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_RECT, (k, k)))
    background = cv2.GaussianBlur(background, (0, 0), ppm * 1.5)
    norm = np.clip(g / np.maximum(background, 1.0), 0.0, 1.0)
    return 1.0 - norm


def _ring_kernel(r_px: float, ppm: float) -> np.ndarray:
    """Zero-mean kernel that responds to a printed bubble outline of radius r_px: the ring against the paper just
    outside it. The inside weighs nothing: it is the student's, and a shaded row once outscored by any edge
    nearby snapped ~3 mm onto paper and read as a confident blank (ADR-0005, 2026-12-06)."""
    R = int(np.ceil(r_px + 0.8 * ppm))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    rr = np.sqrt(xx**2 + yy**2)
    ring = np.abs(rr - r_px) <= 0.3 * ppm
    outside = (rr > r_px + 0.3 * ppm) & (rr <= R)
    k = np.zeros_like(rr, dtype=np.float32)
    k[ring] = 1.0
    k[outside] = -ring.sum() / outside.sum()
    return k


def _ring_response(dark: np.ndarray, t: Template, ppm: float = PX_PER_MM) -> np.ndarray:
    return cv2.filter2D(dark, cv2.CV_32F, _ring_kernel(t.bubble_d_mm / 2 * ppm, ppm))


# --- the page field (ADR-0005, 2026-12-08) ---------------------------------

FINE_MM = 1.0        # a bubble is searched this far from where its block puts it
OUTLIER_MM = 0.6     # a bubble this far from its question's median is left out of the fit
OFF_FIELD_MM = 0.6   # a question whose bubbles sit this far off the field is not a sure read (the fill sample is 1.35 mm)
MAX_OFF_FRACTION = 0.1  # this share of such questions: the field does not describe the page
MIN_BLOCK_MARGIN = 0.025  # a block's best whole-pitch offset must beat the next by this correlation (0.03 rounded)


@dataclass
class PageFit:
    template: Template                          # the template with every bubble centre where the page has it
    shifts: dict[str, tuple[float, float]]      # mean displacement per question, px
    residual_mm: dict[str, float]               # median miss of the question's bubbles from the field
    margin: float                               # smallest whole-pitch margin of any block

    @property
    def misaligned(self) -> bool:
        """The page doesn't fit the template well enough to trust any reading."""
        off = sum(r > OFF_FIELD_MM for r in self.residual_mm.values())
        return self.margin < MIN_BLOCK_MARGIN or off > MAX_OFF_FRACTION * len(self.residual_mm)


def _window_sum(response: np.ndarray, points_px: np.ndarray, s: int) -> np.ndarray:
    h, w = response.shape
    acc = np.zeros((2 * s + 1, 2 * s + 1), np.float32)
    for (x, y) in points_px:
        cx, cy = int(round(x)), int(round(y))
        if s <= cx < w - s and s <= cy < h - s:
            acc += response[cy - s : cy + s + 1, cx - s : cx + s + 1]
    return acc


def _blocks(t: Template) -> list[list]:
    """The questions printed as one column of one kind."""
    out: dict = {}
    for q in t.questions:
        out.setdefault((q.read_rule, round(float(q.centers[..., 0].min()) * 10)), []).append(q)
    return list(out.values())


def _pitch(qs: list) -> tuple[float, float]:
    """(x, y) bubble pitch of a block in mm; a block of one row or column takes the other pitch."""
    c = np.concatenate([q.centers.reshape(-1, 2) for q in qs])
    steps = []  # np.round is half-to-even, the Dart port's is half-away: 0.01 mm at most
    for axis in (0, 1):
        d = np.diff(np.unique(np.round(c[:, axis], 2)))
        d = d[d > 1]
        steps.append(float(np.median(d)) if d.size else 0.0)
    return steps[0] or steps[1] or 6.0, steps[1] or steps[0] or 6.0


def _coarse(dark: np.ndarray, response: np.ndarray, blank: np.ndarray, t: Template, qs: list,
            ppm: float) -> tuple[np.ndarray, float]:
    """Per question of a block, its displacement in px to within the fine search, and the block's margin.
    A bubble lattice looks the same one pitch on, so a page curled by half a pitch locks onto the next row: the
    whole-pitch offset is the one at which the blank paper round the block (labels, headers) matches the print."""
    px, py = _pitch(qs)
    pv = np.array([px, py]) * ppm
    s = int(np.ceil(min(px, py) / 2 * ppm - 1))
    d = np.zeros((len(qs), 2))
    for i, q in enumerate(qs):
        acc = _window_sum(response, q.centers.reshape(-1, 2) * ppm, s)
        iy, ix = np.unravel_index(np.argmax(acc), acc.shape)
        d[i] = ix - s, iy - s
    for i in range(1, len(d)):  # neighbours in a block differ by well under half a pitch
        d[i] += np.round((d[i - 1] - d[i]) / pv) * pv

    h, w = dark.shape
    every = np.concatenate([q.centers.reshape(-1, 2) for q in qs]) * ppm
    r = t.bubble_d_mm / 2 * ppm + 2
    (bx0, by0), (bx1, by1) = every.min(0) - r, every.max(0) + r
    regions = []  # per question: the pixels that tell offsets apart
    for i, q in enumerate(qs):
        c = q.centers.reshape(-1, 2) * ppm
        (x0, y0), (x1, y1) = (c.min(0) - 1.5 * pv).astype(int), (c.max(0) + 1.5 * pv).astype(int)
        yy, xx = np.mgrid[y0:y1, x0:x1]
        border = ~((xx >= bx0) & (xx <= bx1) & (yy >= by0) & (yy <= by1)) | (len(qs) > 1 and i in (0, len(qs) - 1))
        border &= (xx >= 0) & (yy >= 0) & (xx < w) & (yy < h)
        regions.append((xx[border], yy[border]))
    scores = []
    for kx in (-1, 0, 1):
        for ky in (-1, 0, 1):
            want, got = [], []
            for (X, Y), di in zip(regions, d):
                ox, oy = np.round(di + np.array([kx, ky]) * pv).astype(int)
                ok = (X + ox >= 0) & (Y + oy >= 0) & (X + ox < w) & (Y + oy < h)
                want.append(blank[Y[ok], X[ok]])
                got.append(np.minimum(dark[Y[ok] + oy, X[ok] + ox], 0.5))
            a, b = np.concatenate(want), np.concatenate(got)
            cc = float(np.corrcoef(a, b)[0, 1]) if a.size > 10 and a.std() > 0 and b.std() > 0 else -1.0
            scores.append((cc, kx, ky))
    scores.sort(reverse=True)
    return d + np.array(scores[0][1:]) * pv, scores[0][0] - scores[1][0]


def _peak(line: np.ndarray, i: int) -> float:
    """Sub-pixel place of the maximum at index i, by a parabola through its neighbours."""
    if 0 < i < len(line) - 1:
        den = float(line[i - 1]) - 2 * float(line[i]) + float(line[i + 1])
        if den < 0:
            return i + 0.5 * (float(line[i - 1]) - float(line[i + 1])) / den
    return float(i)


def _cubic(points_mm: np.ndarray, t: Template) -> np.ndarray:
    x, y = points_mm[:, 0] / t.width_mm, points_mm[:, 1] / t.height_mm
    return np.stack([x**i * y**j for i in range(4) for j in range(4 - i)], -1)


def _blank(t: Template, ppm: float) -> np.ndarray:
    """The sheet as printed, drawn once per template object and size (read only)."""
    cache = t.__dict__.setdefault("_blanks", {})
    if ppm not in cache:
        cache[ppm] = render(t, dpi=ppm * 25.4)
    return cache[ppm]


def blank_darkness(t: Template, ppm: float = PX_PER_MM) -> np.ndarray:
    """The darkness map of the sheet as printed, nothing filled in."""
    return 1.0 - _blank(t, ppm).astype(np.float32) / 255.0


def fit_page(dark: np.ndarray, t: Template, ppm: float = PX_PER_MM) -> PageFit:
    """Every bubble outline's own displacement, outliers out, one cubic per axis over the whole page."""
    response = _ring_response(dark, t, ppm)
    blank = blank_darkness(t, ppm)
    h, w = dark.shape
    s = int(FINE_MM * ppm)
    at, moved, owner = [], [], []  # per measured bubble: printed (mm), displacement (px), question index
    margin = np.inf
    index = {q.id: n for n, q in enumerate(t.questions)}
    for qs in _blocks(t):
        coarse, block_margin = _coarse(dark, response, blank, t, qs, ppm)
        margin = min(margin, block_margin)
        for q, d in zip(qs, coarse):
            for x, y in q.centers.reshape(-1, 2):
                cx, cy = int(round(x * ppm + d[0])), int(round(y * ppm + d[1]))
                if not (s + 1 <= cx < w - s - 1 and s + 1 <= cy < h - s - 1):
                    continue
                win = response[cy - s : cy + s + 1, cx - s : cx + s + 1]
                iy, ix = np.unravel_index(np.argmax(win), win.shape)
                at.append((x, y))
                moved.append((cx + _peak(win[iy, :], ix) - s - x * ppm, cy + _peak(win[:, ix], iy) - s - y * ppm))
                owner.append(index[q.id])
    if not at:
        return PageFit(t, {}, {q.id: np.inf for q in t.questions}, 0.0)
    at, moved, owner = np.array(at), np.array(moved), np.array(owner)

    keep = np.zeros(len(at), bool)
    for n in np.unique(owner):
        mine = owner == n
        keep[mine] = np.hypot(*(moved[mine] - np.median(moved[mine], 0)).T) <= OUTLIER_MM * ppm
    A, D = _cubic(at[keep], t), moved[keep]
    weight = np.ones(len(D))
    for _ in range(4):  # reweighted least squares: a bubble far off the surface counts less
        coef = np.linalg.lstsq(A * weight[:, None], D * weight[:, None], rcond=None)[0]
        weight = 1.0 / np.maximum(np.hypot(*(A @ coef - D).T), 0.3 * ppm)
    miss = np.hypot(*(_cubic(at, t) @ coef - moved).T) / ppm

    residual, shifts, questions = {}, {}, []
    for n, q in enumerate(t.questions):
        mine = owner == n
        residual[q.id] = float(np.median(miss[mine])) if mine.any() else np.inf
        d = _cubic(q.centers.reshape(-1, 2), t) @ coef
        shifts[q.id] = (float(d[:, 0].mean()), float(d[:, 1].mean()))
        questions.append(replace(q, centers=q.centers + d.reshape(q.centers.shape) / ppm))
    return PageFit(replace(t, questions=questions), shifts, residual, float(margin))


KEY_SQUARE_MM = 4.5  # a key sheet's Name line starts with a solid square this big, centred on the line
KEY_INK = 0.75       # of the corner squares' ink: key sheets 0.98; a pen's name 0.28, but a thick marker's reaches it too


def key_square(dark: np.ndarray, t: Template, ppm: float = PX_PER_MM) -> bool:
    """Does the Name line start with the solid square, alone on clean paper? Within 2 mm of its place, nearly every pixel
    of a 3 mm window is as dark as the corner squares' ink, and the paper 2.8 to 3.6 mm from its middle is not: a name in
    thick marker can be as solid, but its next stroke is there."""
    b = t.name_box
    if b is None:
        return False
    half, r = int(1.5 * ppm), int(2 * ppm)
    inner, outer = int(2.8 * ppm), int(3.6 * ppm)
    cx, cy = int((b.x + KEY_SQUARE_MM / 2) * ppm), int((b.y + b.h / 2) * ppm)
    m = r + outer
    near = dark[cy - m : cy + m + 1, cx - m : cx + m + 1]
    ink = marker_ink(dark, t, ppm)

    def share(mask: np.ndarray, k: int) -> np.ndarray:
        """Dark pixels in the (2k + 1) square round each place searched."""
        s = np.pad(mask.astype(np.int64).cumsum(0).cumsum(1), ((1, 0), (1, 0)))
        i = np.arange(outer, outer + 2 * r + 1)
        lo, hi = i - k, i + k + 1
        return s[np.ix_(hi, hi)] - s[np.ix_(lo, hi)] - s[np.ix_(hi, lo)] + s[np.ix_(lo, lo)]
    solid = share(near >= KEY_INK * ink, half) >= 0.9 * (2 * half + 1) ** 2
    marked = near >= 0.5 * ink
    clean = share(marked, outer) - share(marked, inner) <= 0.05 * ((2 * outer + 1) ** 2 - (2 * inner + 1) ** 2)
    return bool((solid & clean).any())


def fit_sheet(dark: np.ndarray, t: Template, ppm: float = PX_PER_MM) -> tuple[PageFit, Template, bool]:
    """The page fit, the template as printed and whether this is a key sheet: the solid square, and no Student ID
    outlines. Both, as glare or a slip of paper can hide a student's outlines too."""
    page = fit_page(dark, t, ppm)
    if not key_square(dark, t, ppm):
        return page, t, False
    if not page.misaligned and outline_contrast(dark, page.template, {}, ppm).get("student_id", 1.0) >= LOW_CONTRAST:
        return page, t, False
    key = without_id(t)
    return fit_page(dark, key, ppm), key, True


def without_id(t: Template) -> Template:
    """The key sheet of `t`: no Student ID block and no Name line; every other bubble where it was."""
    if "_without_id" not in t.__dict__:
        ids = [q.centers.reshape(-1, 2) for q in t.questions if q.id == "student_id"]
        right, bottom = np.concatenate(ids).max(0) + 3 if ids else (0.0, 0.0)
        top = t.name_box.y + t.name_box.h if t.name_box else 0.0

        def outside(b) -> bool:
            return not (b.x <= right and top <= b.y <= bottom)
        t.__dict__["_without_id"] = replace(
            t, questions=[q for q in t.questions if q.id != "student_id"], name_box=None,
            texts=[x for x in t.texts if outside(x)], boxes=[b for b in t.boxes if outside(b)])
    return t.__dict__["_without_id"]


CORE = 0.6   # fill scores sample this share of the radius: the printed outline stays out
RING = 0.9   # ring scores sample CORE..RING of the radius: a circle drawn inside the outline (ADR-0005, 2026-12-07)


def fill_scores(dark: np.ndarray, t: Template, shifts: dict[str, tuple[float, float]],
                stat=np.mean, ring: bool = False, share: float = CORE) -> dict[str, np.ndarray]:
    """Mean darkness inside each bubble, ignoring the printed outline (or another stat of those pixels): the disc of
    `share` of the radius. With `ring`, of the band between that inside and the outline instead."""
    inner = t.bubble_d_mm / 2 * (RING if ring else share) * PX_PER_MM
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
OUTSIDE = (1.13, 1.7)  # band outside the printed outline, in radii; the next row reaches only 2 of its sectors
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


LOW_CONTRAST = 0.4   # outlines this faint relative to the sheet: glare or overexposure, flag the question
MAX_BOOST = 2.5      # never scale a question's fill scores up by more than this


def outline_contrast(dark: np.ndarray, t: Template, shifts: dict[str, tuple[float, float]],
                     ppm: float = PX_PER_MM) -> dict[str, float]:
    """Darkness of each question's printed outlines relative to the sheet's typical outline.

    Every bubble outline is printed in the same black ink, so it is a local reference: glare or
    overexposure that adds light on top of the paper makes outlines (and marks) lighter. ~1.0 is normal.
    """
    r = t.bubble_d_mm / 2 * ppm
    R = int(np.ceil(r + 0.4 * ppm))
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    ring = np.abs(np.sqrt(xx**2 + yy**2) - r) <= 0.25 * ppm
    h, w = dark.shape
    raw = {}
    for q in t.questions:
        dx, dy = shifts.get(q.id, (0.0, 0.0))
        vals = []
        for (x, y) in q.centers.reshape(-1, 2) * ppm:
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


def clipped(bright: np.ndarray, ceiling: int, t: Template, shifts: dict[str, tuple[float, float]],
            printed: Template | None = None) -> dict[str, bool]:
    """Questions on a highlight blown to the photo's ceiling: a faint mark there is clipped to paper white
    while the black outlines keep their contrast (ADR-0005). `bright` is the aligned brightest channel and
    `ceiling` its clipped plateau (`plateau`): a warm white balance lowers the blue plateau, not the red.
    `white_sheet` looks at the `printed` places: MID_TONE was calibrated there, and a curled overexposed photo
    sampled on its fitted outlines passes for a clean scan."""
    if white_sheet(bright, ceiling, printed or t):
        return {q.id: False for q in t.questions}
    share = fill_scores(bright, t, shifts, stat=lambda px: (px >= ceiling - CLIP_LEVELS).mean())
    return {qid: float(s.sum()) / s.size > MAX_CLIPPED for qid, s in share.items()}


WASHED_INK = 0.65  # printed black lighter than this (photocopy, overexposure): a blank can't be trusted (ADR-0005)


def marker_ink(dark: np.ndarray, t: Template, ppm: float = PX_PER_MM) -> float:
    """Darkness of the sheet's printed black: median over the 4 markers of the darkest tenth (90th percentile of the
    darkness map) inside each square, whatever its bit pattern. A photocopy lightens its toner and drops faint pencil
    grey to paper with it (0.39-0.52 on the frames that did). Dim window light and overexposure lower it too: printed
    half sheets measure median 0.68, p5 0.55, 38% under WASHED_INK (ADR-0005, 2026-12-05), so those get the flags too."""
    P = ppm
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
MIDDLE = 0.25  # the middle disc, in radii: an X crosses there, so it is the X's darkest part
MIDDLE_INK = 0.5  # a middle lighter than the rest yet this share of `low`: pencil shine on a fill, not paper


def solid_marks(scores: dict[str, np.ndarray], quarters: dict[str, np.ndarray], tops: dict[str, np.ndarray],
                sectors: dict[str, np.ndarray], th: Thresholds,
                middles: dict[str, np.ndarray] | None = None) -> dict[str, np.ndarray]:
    """A bubble that scores as a mark while a quarter of its inside is still paper is a line or a tick through it,
    not a shaded mark: score it unsure, so it is flagged, never read. Real marks keep that quarter above `low`
    (corpora, 2026-12-06: lowest 0.08 of the low-high gap); a pen line through a blank drops far under it. A wide
    pen's X or tick can darken that quarter too, but leaves it far lighter than its own ink (`tops`), or a sector of
    the inside nearly paper (`sectors`, CROSS): the same (ADR-0005, 2026-12-07). The `tops` test skips a fill whose
    middle (`middles`, MIDDLE) is its lightest part yet inked: pencil shine, while an X is darkest where it crosses
    (ADR-0005, 2026-12-09)."""
    unsure = (th.low + th.high) / 2
    middles = scores if middles is None else middles
    return {qid: np.where((s >= th.high) & ((quarters[qid] < th.low)
                                            | ((quarters[qid] < STROKE * tops[qid])
                                               & ~((middles[qid] < s) & (middles[qid] >= MIDDLE_INK * th.low)))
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

def _otsu(s: np.ndarray) -> tuple[float, float] | None:
    """1-D Otsu on sorted scores: the (lower, upper) cluster means of the split that maximises between-class variance."""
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
    return split


def sheet_thresholds(all_scores: np.ndarray) -> Thresholds:
    s = np.sort(np.asarray(all_scores, dtype=np.float64))
    empty, filled = float(np.median(s)), float(np.median(s)) + 0.6
    if len(s) >= 2:
        split = _otsu(s)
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


BLOCK_SHARE = 0.5   # a block reads with its own thresholds only with marks in at least this share of its rows
BLOCK_GAP = 0.08    # ... its marks at least this much darker than its empties (pencil sheen: 0.14-0.15)
BLOCK_SIGMAS = 10   # ... and that gap this many times its empties' spread (MAD; sheen blocks: 20-28)


def block_thresholds(scores: np.ndarray, expected: int, th: Thresholds) -> Thresholds:
    """The thresholds of one printed block (`_blocks`): the sheet's, or the block's own when its marks are lighter.

    Pencil sheen lightens the answers while a darker ID sets the sheet's split, so every answer fell in the unsure
    band (ADR-0005, 2026-12-09). The block's own split takes the sheet's shares of its gap, without the absolute
    floors, and only when the block is mostly answered (`expected`: the marks a full block has) and its marks
    stand clear of its empties' noise: a mostly blank block keeps the sheet's thresholds."""
    s = np.sort(np.asarray(scores, dtype=np.float64))
    split = _otsu(s) if len(s) >= 2 else None
    if not split or split[1] <= split[0]:  # all alike: no marks' cluster
        return th
    mid = (split[0] + split[1]) / 2
    lower = s[s < mid]
    empty = float(np.median(lower))
    sigma = 1.4826 * float(np.median(np.abs(lower - empty)))
    gap = float(split[1]) - empty
    if (s >= mid).sum() < BLOCK_SHARE * expected or gap < BLOCK_GAP or gap < BLOCK_SIGMAS * sigma:
        return th
    own = Thresholds(empty=empty, filled=float(split[1]), ghost=empty + 0.15 * gap, low=empty + 0.35 * gap,
                     high=empty + 0.65 * gap)
    return own if own.high < th.high else th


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
# entry points
# ---------------------------------------------------------------------------

GATE_LONG_SIDE = 1600  # a preview frame is 1200x1600
GATE_PX_PER_MM = 4.0


def preview_gate(image: np.ndarray, templates: Template | Mapping[int, Template]) -> bool:
    """Would a photo of this preview frame line up? The same alignment steps at 4 px/mm: 4 squares (one may be
    located), the fit check, and the page field's confidence rule. It cannot see glare or pencil shine."""
    if isinstance(templates, Template):
        templates = {templates.id: templates}
    gray = _to_gray(image)
    scale = GATE_LONG_SIDE / max(gray.shape)
    if scale < 1:
        gray = cv2.resize(gray, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
    markers = locate_fourth(gray, detect_markers(gray), templates, GATE_PX_PER_MM)
    try:
        t = identify_template(markers, templates)
        aligned = align(gray, t, markers, ppm=GATE_PX_PER_MM)[0]
    except ScanError:
        return False
    dark = darkness_map(aligned, t.bubble_d_mm, GATE_PX_PER_MM)
    return not fit_sheet(dark, t, GATE_PX_PER_MM)[0].misaligned


def scan(image: np.ndarray, templates: Template | Mapping[int, Template], keep_aligned: bool = False, *,
         max_marker_fit_mm: float = MAX_MARKER_FIT_MM) -> ScanResult:
    if isinstance(templates, Template):
        templates = {templates.id: templates}
    gray = _to_gray(image)
    markers = locate_fourth(gray, detect_markers(gray), templates)
    if not markers:
        raise ScanError("no markers found: is the whole sheet in the photo?")
    t = identify_template(markers, templates)
    aligned, n_found, fit = align(gray, t, markers, max_marker_fit_mm=max_marker_fit_mm)
    dark = darkness_map(aligned, t.bubble_d_mm)
    page, t, key_sheet = fit_sheet(dark, t)
    if page.misaligned:
        raise ScanError("the sheet doesn't line up (bent page or a blurry photo): "
                        "flatten the sheet, hold the phone still and retake it")
    printed, t, shifts = t, page.template, {}  # every bubble now has its own centre
    contrast = outline_contrast(dark, t, shifts)
    bright = brightest_channel(image)
    blown = clipped(align(bright, t, markers, max_marker_fit_mm=max_marker_fit_mm)[0], plateau(bright), t, shifts, printed)
    raw = compensate_contrast(fill_scores(dark, t, shifts), contrast)
    th = sheet_thresholds(np.concatenate([s.ravel() for s in raw.values()]))
    ths = {}
    for qs in _blocks(printed):  # the printed sheet's blocks: the fitted centres would split them
        expected = sum(q.shape[1] if q.read_rule == "digit_columns" else q.shape[0] for q in qs)
        b = block_thresholds(np.concatenate([raw[q.id].ravel() for q in qs]), expected, th)
        ths.update({q.id: b for q in qs})
    quarters = compensate_contrast(fill_scores(dark, t, shifts, stat=quarter), contrast)
    tops = compensate_contrast(fill_scores(dark, t, shifts, stat=top), contrast)
    crosses = sector_scores(dark, t, shifts, CROSS)
    middles = compensate_contrast(fill_scores(dark, t, shifts, share=MIDDLE), contrast)
    washed = marker_ink(dark, t) < WASHED_INK
    rings = compensate_contrast(fill_scores(dark, t, shifts, ring=True), contrast)
    outsides = compensate_contrast({qid: v[..., OPEN] for qid, v in sector_scores(dark, t, shifts, OUTSIDE).items()},
                                   contrast)
    scores, circles = {}, {}
    for part in {id(v): v for v in ths.values()}.values():  # the questions read with the same thresholds together
        ids = [qid for qid in raw if ths[qid] is part]

        def sub(d: dict) -> dict:
            return {qid: d[qid] for qid in ids}
        scores.update(solid_marks(sub(raw), sub(quarters), sub(tops), sub(crosses), part, sub(middles)))
        circles.update(circled(sub(scores), sub(rings), part, sub(outsides)))

    responses, flags = {}, []
    for q in t.questions:
        value, fl = read_question(q, scores[q.id], ths[q.id])
        responses[q.id] = value
        lines = [tuple(map(int, rc)) for rc in np.argwhere(scores[q.id] != raw[q.id])]
        if lines and all(set(f.cells) <= set(lines) for f in fl):  # only the lines are unsure: say what they are
            # ink round a lighter middle is a circle or a donut; an X, a tick or a line darkens the middle most
            reason = "circled" if all(rings[q.id][rc] >= raw[q.id][rc] for rc in lines) else "stroke"
            fl = [Flag(q.id, reason, lines, read_question(q, np.where(scores[q.id] != raw[q.id], 0.0,
                                                                      scores[q.id]), ths[q.id])[0])]
        if not fl and circles[q.id]:  # the middle reads blank, the ring doesn't: not a sure blank
            fl = [Flag(q.id, "circled", circles[q.id], value)]
        if not fl and page.residual_mm[q.id] > OFF_FIELD_MM:  # its bubbles are not where the page field says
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
                      aligned if keep_aligned else None, page.shifts, fit, key_sheet)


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
        if q.id not in result.fill_scores:
            continue  # a key sheet has no Student ID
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
