"""Automatic layout: turn a quiz spec (a list of sections) into a template dict.

A section is one answer type plus how many questions; see the plan / README for the spec format.
Questions are numbered 1, 2, 3… in section order and flow into columns, left to right. A full page that
cannot hold a quiz below the ID block is laid out again with columns beside it (spec 2026-12-06-sheet-100).
"""

from __future__ import annotations

import json
import string
from pathlib import Path

from .template import MAX_TEMPLATE_ID, TemplateError, from_dict

PAPERS = {"a4": (210.0, 297.0), "letter": (215.9, 279.4)}
BUBBLE_D, PITCH_X, PITCH_Y = 4.5, 6.5, 6.0
MARKER_SIZE, MARKER_MARGIN = 12.0, 8.0
ID_X, ID_Y = 30.0, 56.0
# Classic full pages place nothing beside the ID block; a quiz that does not fit is laid out again
# beside it (spec 2026-12-06-sheet-100).
Y_TOP = ID_Y + 9 * PITCH_Y + 14             # 124: top of the question area
LEFT, RIGHT_MARGIN, BOTTOM_MARGIN = 20.0, 20.0, 24.0
COLUMN_GAP = 8.0
# Half page (2 per A4): the cut sheet, and its question area beside the ID block (titles at y 55,
# first row y 67). Full-page sheets keep the constants above and stay format 1.
HALF_PAGE = (210.0, 148.5)
HALF_Y_TOP = 52.0
# Letters inside the bubbles on multi-up sheets; set once by the letters A/B (spec). A spec's
# "letters" overrides it (the photo kit prints both variants).
LETTERS_IN_BUBBLES = False
LABEL_GAP = PITCH_X * 0.75                  # template.py puts row labels this far left of the first bubble
SPLITTABLE = {"options", "true_false", "multi_select", "ordinal_scale"}
TITLES = {"options": "Choose one", "true_false": "True / False", "multi_select": "Select all that apply"}


class LayoutError(TemplateError):
    """The quiz spec cannot be laid out on one page."""


# Width in mm of each printable ASCII character at the two text sizes layout measures, taken once
# from cv2 5.0 getTextSize at 300 dpi (render.py's font, size and thickness). A fixed table keeps
# layout independent of the installed OpenCV and lets the app (Dart) lay out identical sheets.
TEXT_WIDTHS: dict[str, dict[str, float]] = json.loads((Path(__file__).parent / "text_widths.json").read_text())


def _text_mm(text: str, size_mm: float) -> float:
    """Printed width of a text: the sum of its characters' widths (an upper bound: no kerning).

    A character missing from the table counts as the widest one, so it can only widen a column."""
    widths = TEXT_WIDTHS[str(size_mm)]
    widest = max(widths.values())
    return sum(widths.get(ch, widest) for ch in text)


def _section_block(sec: dict, first: int) -> tuple[dict, list[str], list[str], float, float]:
    """Block dict without position, its row labels, column labels, above-height and title offset."""
    kind = sec["type"]
    if kind in SPLITTABLE:
        count = int(sec["count"])
        if count < 1:
            raise ValueError("count must be at least 1")
        if kind == "true_false":
            block, cols = {"type": kind}, ["T", "F"]
            title = TITLES[kind]
        elif kind == "ordinal_scale":
            lo, hi = int(sec["min"]), int(sec["max"])
            if hi <= lo:
                raise ValueError("max must be greater than min")
            block, cols = {"type": kind, "min": lo, "max": hi}, [str(v) for v in range(lo, hi + 1)]
            title = f"Rate {lo} to {hi}"
        else:
            n = int(sec["options"])
            if not 2 <= n <= 26:
                raise ValueError("options must be 2..26")
            block, cols = {"type": kind, "options": n}, list(string.ascii_uppercase[:n])
            title = TITLES[kind]
        rows = [str(first + r) for r in range(count)]
        return {**block, "title": title}, rows, cols, 2.5 * PITCH_Y, -LABEL_GAP
    qid, label = f"q{first}", f"{first}."
    if kind == "numerical":
        digits = int(sec["digits"])
        if digits < 1:
            raise ValueError("digits must be at least 1")
        return ({"type": kind, "id": qid, "label": label, "digits": digits},
                list("0123456789"), [str(i + 1) for i in range(digits)], 2.6 * PITCH_Y, -PITCH_X / 2)
    if kind == "matrix":
        rows, cols = [str(r) for r in sec["rows"]], [str(c) for c in sec["columns"]]
        if not rows or not cols:
            raise ValueError("rows and columns must not be empty")
        return ({"type": kind, "id": qid, "label": label, "rows": rows, "columns": cols},
                rows, cols, 2.6 * PITCH_Y, 0.0)
    if kind == "ranking":
        items = [str(i) for i in sec["items"]]
        if len(items) < 2:
            raise ValueError("ranking needs at least 2 items")
        return ({"type": kind, "id": qid, "label": label, "items": items},
                items, [str(i + 1) for i in range(len(items))], 2.6 * PITCH_Y, 0.0)
    raise ValueError("unknown section type")


def layout_sheet(spec: dict) -> dict:
    """Quiz spec -> template dict (format 1, or 2 for per_page 2). Raises LayoutError if it does not fit.

    A full page is laid out as before first, so every sheet that fitted keeps its exact template; only a quiz that
    does not fit is laid out again with columns beside the ID block (spec 2026-12-06-sheet-100)."""
    try:
        return _layout(spec, beside=False)
    except LayoutError:
        if spec.get("per_page", 1) != 1:
            raise
        return _layout(spec, beside=True)


def _layout(spec: dict, beside: bool) -> dict:
    tid = spec.get("id")
    if not (isinstance(tid, int) and 0 <= tid <= MAX_TEMPLATE_ID):
        raise LayoutError(f"id must be a whole number 0..{MAX_TEMPLATE_ID}, not {tid!r}")
    paper = spec.get("paper", "a4")
    if paper not in PAPERS:
        raise LayoutError(f"paper must be one of {sorted(PAPERS)}, not {paper!r}")
    digits = spec.get("student_id_digits", 6)
    if not (isinstance(digits, int) and 4 <= digits <= 12):
        raise LayoutError(f"student_id_digits must be 4..12, not {digits!r}")
    per_page = spec.get("per_page", 1)
    if type(per_page) is not int or per_page not in (1, 2, 4):
        raise LayoutError(f"per_page must be 1, 2 or 4, not {per_page!r}")
    if per_page == 4:
        raise LayoutError("4 per page is not available yet")
    if per_page == 1 and "letters" in spec:  # format 1 cannot store it; a kit's A and B would print the same
        raise LayoutError("letters are only on 2 or 4 per page")
    beside_x = ID_X + (digits - 1) * PITCH_X + BUBBLE_D / 2 + COLUMN_GAP

    def top(x: float) -> float:  # a column clear of the ID block starts beside it, as on the half page
        return HALF_Y_TOP if beside and x >= beside_x else y_top

    if per_page == 1:
        (width, height), y_top, left = PAPERS[paper], Y_TOP, LEFT
    elif paper != "a4":
        raise LayoutError(f"{per_page} per page is only on A4 paper")
    else:  # columns start beside the ID block, a column gap right of its bubbles
        (width, height), y_top = HALF_PAGE, HALF_Y_TOP
        left = beside_x

    blocks: list[dict] = [{"type": "code", "id": "student_id", "label": "Student ID", "digits": digits,
                           "x_mm": ID_X, "y_mm": ID_Y, "required": True}]
    right, bottom = width - RIGHT_MARGIN, height - BOTTOM_MARGIN - BUBBLE_D / 2  # lowest bubble centre
    col_x, col_w, y = left, 0.0, top(left)
    number = 1

    for i, sec in enumerate(spec.get("sections", [])):
        kind = sec.get("type")
        where = f"section {i} ({kind})"
        try:
            block, rows, cols, above, title_dx = _section_block(sec, number)
        except (KeyError, ValueError, TypeError) as e:
            raise LayoutError(f"{where}: {e}") from None
        splits = kind in SPLITTABLE
        # room for row labels: 9 mm for question numbers, 1.8 mm per character for matrix/ranking
        # labels. Printed text may reach at most half a column gap past its column, so it can never
        # land on a bubble of the neighbouring column (a printed stroke there could read as a mark).
        rule = 9.0 if splits or kind == "numerical" else 1.8 * max(map(len, rows)) + 3
        label_w = max(rule, max(_text_mm(r, 2.8) for r in rows) + LABEL_GAP - COLUMN_GAP / 2)
        grid_w = label_w + (len(cols) - 1) * PITCH_X + BUBBLE_D / 2
        title = block.get("title") or block.get("label", "")
        width_first = max(grid_w, label_w + title_dx + _text_mm(title, 3.0) - COLUMN_GAP / 2)

        todo, first_chunk = len(rows) if splits else 1, True
        while todo:
            w = width_first if first_chunk else grid_w
            y0 = y + above
            fit = int((bottom - y0) // PITCH_Y) + 1 if y0 <= bottom else 0
            if splits:
                fit = min(fit, todo)
            elif fit < len(rows):
                fit = 0  # numerical, matrix and ranking never split
            if fit == 0 or col_x + w > right:
                if y == top(col_x):  # an empty column and it still does not fit
                    raise LayoutError(f"{where} does not fit on one page")
                col_x, col_w = col_x + col_w + COLUMN_GAP, 0.0
                y = top(col_x)
                continue
            b = {**block, "x_mm": round(col_x + label_w, 2), "y_mm": round(y0, 2)}
            if splits:
                b.update(first=number, count=fit)
                if not first_chunk:
                    b.pop("title")
                number += fit
                todo -= fit
                y = y0 + fit * PITCH_Y
            else:
                number += 1
                todo = 0
                y = y0 + len(rows) * PITCH_Y
            blocks.append(b)
            col_w = max(col_w, w)
            first_chunk = False

    doc = {
        "format": 1 if per_page == 1 else 2, "id": spec["id"], "name": spec.get("name", ""),
        "page": {"width_mm": width, "height_mm": height},
        "bubble": {"diameter_mm": BUBBLE_D, "pitch_x_mm": PITCH_X, "pitch_y_mm": PITCH_Y},
        "marker": {"size_mm": MARKER_SIZE, "margin_mm": MARKER_MARGIN},
        "name_field": {"x_mm": 20, "y_mm": 26, "w_mm": width - 40, "h_mm": 10},
        "blocks": blocks,
    }
    if per_page > 1:
        letters = spec.get("letters", LETTERS_IN_BUBBLES)
        if type(letters) is not bool:
            raise LayoutError(f"letters must be true or false, not {letters!r}")
        doc["print"] = {"paper": "a4", "per_page": per_page}
        doc["bubble"]["letters"] = letters
    from_dict(doc)  # self-check: a layout bug must never produce an overlapping or off-page sheet
    return doc
