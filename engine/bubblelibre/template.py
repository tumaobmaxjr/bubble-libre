"""Templates: the JSON description of a sheet, expanded into questions and bubble positions.

All coordinates are in template space: millimetres from the top-left corner of the page.
See GLOSSARY.md and ADR-0001 / ADR-0004.
"""

from __future__ import annotations

import json
import string
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

# Format 2 = format 1 + how the cut sheet is printed ("print") and whether bubbles carry letters.
FORMATS = (1, 2)

# Markers use ArUco DICT_5X5_1000. Each corner owns a block of 250 marker ids:
# marker id = corner * 250 + value. Corners 0, 1 carry template_id // 250 and corners 2, 3 carry
# template_id % 250, so any 3 markers hold one of each pair: 62,500 template IDs.
MARKER_BLOCK = 250
MAX_TEMPLATE_ID = MARKER_BLOCK * MARKER_BLOCK - 1
CORNERS = ("top_left", "top_right", "bottom_right", "bottom_left")

READ_RULES = ("single", "multi", "digit_columns", "ranking")


@dataclass
class Question:
    id: str
    label: str
    answer_type: str
    read_rule: str
    row_labels: list[str]
    col_labels: list[str]
    centers: np.ndarray  # (rows, cols, 2) bubble centres in mm
    required: bool = False

    @property
    def shape(self) -> tuple[int, int]:
        return self.centers.shape[0], self.centers.shape[1]


@dataclass
class Text:
    x: float
    y: float
    text: str
    size: float = 3.0  # cap height in mm
    align: str = "left"  # left | right | center
    header: bool = False  # a column letter or ID digit label; letters sheets print it inside the bubbles instead


@dataclass
class Box:
    """A rectangle printed on the sheet, e.g. a write-in box above a code column."""

    x: float
    y: float
    w: float
    h: float


@dataclass
class Template:
    id: int
    name: str
    width_mm: float
    height_mm: float
    bubble_d_mm: float
    marker_size_mm: float
    marker_margin_mm: float
    questions: list[Question]
    texts: list[Text] = field(default_factory=list)
    boxes: list[Box] = field(default_factory=list)
    name_box: Box | None = None  # where the student writes their name; cropped from scans
    per_page: int = 1  # copies printed per A4 page; the page above is the cut sheet
    letters: bool = False  # option letters / digits printed inside the bubbles

    def question(self, qid: str) -> Question:
        for q in self.questions:
            if q.id == qid:
                return q
        raise KeyError(qid)

    def marker_squares_mm(self) -> dict[int, np.ndarray]:
        """Corner index -> (4, 2) marker corners in mm, ordered TL, TR, BR, BL (ArUco order)."""
        m, s, w, h = self.marker_margin_mm, self.marker_size_mm, self.width_mm, self.height_mm
        origins = {0: (m, m), 1: (w - m - s, m), 2: (w - m - s, h - m - s), 3: (m, h - m - s)}
        return {
            c: np.array([[x, y], [x + s, y], [x + s, y + s], [x, y + s]], dtype=np.float64)
            for c, (x, y) in origins.items()
        }

    def marker_ids(self) -> dict[int, int]:
        high, low = divmod(self.id, MARKER_BLOCK)
        return {c: c * MARKER_BLOCK + (high if c < 2 else low) for c in range(4)}

    def all_centers(self) -> np.ndarray:
        return np.concatenate([q.centers.reshape(-1, 2) for q in self.questions])


def decode_marker(marker_id: int) -> tuple[int, int]:
    """Marker id -> (corner, value)."""
    return divmod(marker_id, MARKER_BLOCK)


class TemplateError(ValueError):
    pass


# ---------------------------------------------------------------------------
# Loading and expanding blocks
# ---------------------------------------------------------------------------

def load(path: str | Path) -> Template:
    with open(path) as f:
        return from_dict(json.load(f))


def from_dict(doc: dict) -> Template:
    fmt = doc.get("format")
    if fmt not in FORMATS:
        raise TemplateError(f"unsupported template format {fmt!r}, expected one of {FORMATS}")
    tid = int(doc["id"])
    if not 0 <= tid <= MAX_TEMPLATE_ID:
        raise TemplateError(f"template id must be 0..{MAX_TEMPLATE_ID}")

    page = doc.get("page", {})
    bub = doc.get("bubble", {})
    t = Template(
        id=tid,
        name=doc.get("name", ""),
        width_mm=float(page.get("width_mm", 210)),
        height_mm=float(page.get("height_mm", 297)),
        bubble_d_mm=float(bub.get("diameter_mm", 4.5)),
        marker_size_mm=float(doc.get("marker", {}).get("size_mm", 12)),
        marker_margin_mm=float(doc.get("marker", {}).get("margin_mm", 8)),
        questions=[],
    )
    if fmt == 2:
        prt = doc.get("print")
        if not isinstance(prt, dict) or prt.get("paper") != "a4" or type(prt.get("per_page")) is not int \
                or prt["per_page"] not in (2, 4):
            raise TemplateError(f"format 2 needs print {{paper: a4, per_page: 2 or 4}}, not {prt!r}")
        if type(bub.get("letters", False)) is not bool:
            raise TemplateError(f"bubble letters must be true or false, not {bub.get('letters')!r}")
        t.per_page, t.letters = prt["per_page"], bub.get("letters", False)
    pitch_x = float(bub.get("pitch_x_mm", 6.5))
    pitch_y = float(bub.get("pitch_y_mm", 6.0))

    if "name_field" in doc:
        nf = doc["name_field"]
        try:
            t.name_box = Box(float(nf["x_mm"]), float(nf["y_mm"]), float(nf["w_mm"]), float(nf["h_mm"]))
        except KeyError as e:
            raise TemplateError(f"name field: missing field {e}") from None

    if t.name:
        t.texts.append(Text(t.width_mm / 2, t.marker_margin_mm + t.marker_size_mm / 2 + 2, t.name, 4.5, "center"))
    for txt in doc.get("texts", []):
        t.texts.append(Text(txt["x_mm"], txt["y_mm"], txt["text"], txt.get("size_mm", 3.0), txt.get("align", "left")))

    for i, block in enumerate(doc.get("blocks", [])):
        try:
            _expand_block(t, block, pitch_x, pitch_y)
        except KeyError as e:
            raise TemplateError(f"block {i} ({block.get('type')}): missing field {e}") from None

    validate(t)
    return t


def _grid(x0: float, y0: float, rows: int, cols: int, px: float, py: float) -> np.ndarray:
    xs = x0 + px * np.arange(cols)
    ys = y0 + py * np.arange(rows)
    gx, gy = np.meshgrid(xs, ys)
    return np.stack([gx, gy], axis=-1).astype(np.float64)


def _expand_block(t: Template, b: dict, pitch_x: float, pitch_y: float) -> None:
    kind = b["type"]
    x0, y0 = float(b["x_mm"]), float(b["y_mm"])
    px = float(b.get("pitch_x_mm", pitch_x))
    py = float(b.get("pitch_y_mm", pitch_y))
    required = bool(b.get("required", False))
    label_gap = px * 0.75

    if kind in ("options", "true_false", "multi_select", "ordinal_scale"):
        if kind == "true_false":
            cols = b.get("labels", ["T", "F"])
        elif kind == "ordinal_scale":
            cols = [str(v) for v in range(int(b["min"]), int(b["max"]) + 1)]
        else:
            cols = b.get("labels") or list(string.ascii_uppercase[: int(b["options"])])
        rule = "multi" if kind == "multi_select" else "single"
        first, count = int(b["first"]), int(b["count"])
        if b.get("title"):
            t.texts.append(Text(x0 - label_gap, y0 - 2 * py, b["title"], 3.0, "left"))
        for c, lab in enumerate(cols):  # column headers
            t.texts.append(Text(x0 + c * px, y0 - py * 0.85, lab, 2.6, "center", header=True))
        for r in range(count):
            n = first + r
            centers = _grid(x0, y0 + r * py, 1, len(cols), px, py)
            t.questions.append(Question(f"q{n}", str(n), kind, rule, [str(n)], list(cols), centers, required))
            t.texts.append(Text(x0 - label_gap, y0 + r * py, f"{n}", 2.8, "right"))

    elif kind in ("numerical", "code"):
        digits = int(b["digits"])
        alphabet = list(b.get("alphabet", "0123456789"))
        qid = b["id"]
        label = b.get("label", qid)
        centers = _grid(x0, y0, len(alphabet), digits, px, py).copy()
        t.questions.append(Question(qid, label, kind, "digit_columns", alphabet, [str(i + 1) for i in range(digits)], centers, required))
        # write-in boxes above each column, row labels on the left
        for c in range(digits):
            t.boxes.append(Box(x0 + c * px - px / 2 + 0.4, y0 - py * 1.9, px - 0.8, py * 1.2))
        for r, ch in enumerate(alphabet):
            t.texts.append(Text(x0 - label_gap, y0 + r * py, ch, 2.6, "right", header=True))
        t.texts.append(Text(x0 - px / 2, y0 - py * 2.6, label, 3.0, "left"))

    elif kind == "matrix":
        rows, cols = list(b["rows"]), [str(c) for c in b["columns"]]
        qid = b["id"]
        centers = _grid(x0, y0, len(rows), len(cols), px, py)
        t.questions.append(Question(qid, b.get("label", qid), kind, "single", rows, cols, centers, required))
        for c, lab in enumerate(cols):
            t.texts.append(Text(x0 + c * px, y0 - py * 0.85, lab, 2.6, "center", header=True))
        for r, lab in enumerate(rows):
            t.texts.append(Text(x0 - label_gap, y0 + r * py, lab, 2.8, "right"))
        if b.get("label"):
            t.texts.append(Text(x0, y0 - py * 1.8, b["label"], 3.0, "left"))

    elif kind == "ranking":
        items = list(b["items"])
        cols = [str(i + 1) for i in range(len(items))]
        qid = b["id"]
        centers = _grid(x0, y0, len(items), len(cols), px, py)
        t.questions.append(Question(qid, b.get("label", qid), kind, "ranking", items, cols, centers, required))
        for c, lab in enumerate(cols):
            t.texts.append(Text(x0 + c * px, y0 - py * 0.85, lab, 2.6, "center", header=True))
        for r, lab in enumerate(items):
            t.texts.append(Text(x0 - label_gap, y0 + r * py, lab, 2.8, "right"))
        if b.get("label"):
            t.texts.append(Text(x0, y0 - py * 1.8, b["label"], 3.0, "left"))

    else:
        raise TemplateError(f"unknown block type {kind!r}")


def validate(t: Template) -> None:
    ids = [q.id for q in t.questions]
    dupes = {i for i in ids if ids.count(i) > 1}
    if dupes:
        raise TemplateError(f"duplicate question ids: {sorted(dupes)}")
    if not t.questions:
        return

    pts = t.all_centers()
    r = t.bubble_d_mm / 2
    # inside the page and clear of the markers
    keep_out = t.marker_margin_mm + t.marker_size_mm + r + 1.0
    for (x, y) in pts:
        if not (r < x < t.width_mm - r and r < y < t.height_mm - r):
            raise TemplateError(f"bubble at ({x:.1f}, {y:.1f}) mm is off the page")
        near_x = x < keep_out or x > t.width_mm - keep_out
        near_y = y < keep_out or y > t.height_mm - keep_out
        if near_x and near_y:
            raise TemplateError(f"bubble at ({x:.1f}, {y:.1f}) mm is too close to a marker")
    if t.name_box:
        b = t.name_box
        for (x, y) in pts:
            if b.x - r < x < b.x + b.w + r and b.y - r < y < b.y + b.h + r:
                raise TemplateError(f"bubble at ({x:.1f}, {y:.1f}) mm is inside the name field")
    # no overlapping bubbles (also catches blocks placed on top of each other)
    d = np.sqrt(((pts[:, None, :] - pts[None, :, :]) ** 2).sum(-1))
    np.fill_diagonal(d, np.inf)
    if d.min() < t.bubble_d_mm + 0.8:
        i, j = np.unravel_index(np.argmin(d), d.shape)
        raise TemplateError(f"bubbles overlap or touch near ({pts[i][0]:.1f}, {pts[i][1]:.1f}) mm")
