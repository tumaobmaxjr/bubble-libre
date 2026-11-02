"""Photo kit for the real-photo corpus (ADR-0007): a printable sheet, one page of fill instructions
per sheet copy, and the matching label files, so photos come back already labelled."""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from .layout import layout_sheet
from .render import render, save
from .synth import random_response
from .template import Template, from_dict

PRINTED_SHEETS = 5  # sheets 1-5 on printed copies, the rest on photocopies
PEN_EVERY = 4       # every 4th sheet in pen (no faint or erased marks: pen can't do them)

GUIDE = """BubbleLibre photo kit

1. Print sheet.pdf. Sheets 1-{printed} use printed copies; photocopy the rest.
2. Fill each copy exactly as its page in this file says.
   Write "Sheet NN" on the Name line. Use pencil unless the page says pen.
   "faint" = press very lightly. "double" = fill both bubbles.
   "erase X, then mark Y" = fill X, erase it as well as you can, then fill Y.
3. Photograph each sheet 2-3 times in different conditions:
   desk lamp, window daylight, a shadow across the page, phone tilted,
   from far away, with flash. All four black corner squares must be in the photo.
4. Name each photo sNN-<phone>-<condition>.jpg (e.g. s07-pixel7-lamp.jpg)
   and put it in corpus/ next to sNN.json.
5. Never use real student names or IDs.
"""


def _letters(q, cells) -> str:
    return " and ".join(q.col_labels[c] for _, c in cells)


def fill_plan(t: Template, rng: np.random.Generator, ink: str = "pencil"):
    """Random answers plus one faint, one double and one erased mark (double only in pen).

    Returns (labels, expect_flags, marks, lines): marks are (qid, row, col, mark kind) for synth.draw_mark,
    lines are the human instructions.
    """
    singles = [q for q in t.questions if q.read_rule == "single" and q.shape[0] == 1]
    problems = ["double"] if ink == "pen" else ["faint", "double", "erased"]
    picks = rng.choice(len(singles), size=len(problems), replace=False)
    chosen = dict(zip((singles[i].id for i in picks), problems))

    labels, marks, lines = {}, [], []
    for q in t.questions:
        problem = chosen.get(q.id)
        value, cells = random_response(q, rng, blank_rate=0.0 if problem else 0.05)
        labels[q.id] = value
        if q.read_rule == "digit_columns":
            lines.append(f"{q.label}: {value}")
            marks += [(q.id, r, c, ink) for r, c in cells]
            continue
        others = [(0, c) for c in range(q.shape[1]) if (0, c) not in cells]
        if problem == "faint":
            marks += [(q.id, r, c, "faint") for r, c in cells]
            lines.append(f"Q{q.label}: {_letters(q, cells)} (faint)")
        elif problem == "double":
            extra = others[int(rng.integers(len(others)))]
            marks += [(q.id, r, c, ink) for r, c in cells + [extra]]
            labels[q.id] = None  # a double mark has no single answer: it must be flagged
            lines.append(f"Q{q.label}: {_letters(q, sorted(cells + [extra]))} (double)")
        elif problem == "erased":
            gone = others[int(rng.integers(len(others)))]
            marks += [(q.id, *gone, "erased")] + [(q.id, r, c, ink) for r, c in cells]
            lines.append(f"Q{q.label}: erase {_letters(q, [gone])}, then mark {_letters(q, cells)}")
        else:
            marks += [(q.id, r, c, ink) for r, c in cells]
            lines.append(f"Q{q.label}: {_letters(q, cells) or '(leave blank)'}")
    return labels, set(chosen), marks, lines


def _page(title: str, lines: list[str], columns: int = 1) -> Image.Image:
    page = Image.new("L", (1240, 1754), 255)  # A4 at 150 dpi
    d = ImageDraw.Draw(page)
    d.text((90, 80), title, fill=0, font=ImageFont.load_default(size=40))
    font = ImageFont.load_default(size=26)
    per_col = -(-len(lines) // columns)
    for i, line in enumerate(lines):
        col, row = divmod(i, per_col)
        d.text((90 + col * 360, 170 + row * 36), line, fill=0, font=font)
    return page


def write_kit(spec_path: str | Path, out: str | Path, count: int, seed: int) -> None:
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    doc = layout_sheet(json.loads(Path(spec_path).read_text()))
    (out / "template.json").write_text(json.dumps(doc, indent=1, ensure_ascii=False))
    t = from_dict(doc)
    save(render(t, 300), out / "sheet.pdf")

    guide = GUIDE.format(printed=PRINTED_SHEETS)
    (out / "KIT.md").write_text(guide)
    pages = [_page("How to use this kit", guide.splitlines()[2:])]
    rng = np.random.default_rng(seed)
    for i in range(1, count + 1):
        ink = "pen" if i % PEN_EVERY == 0 else "pencil"
        labels, expect, _, lines = fill_plan(t, rng, ink)
        (out / f"s{i:02d}.json").write_text(json.dumps(
            {"responses": labels, "expect_flags": sorted(expect), "ink": ink}, indent=1))
        paper = "printed copy" if i <= PRINTED_SHEETS else "photocopy"
        pages.append(_page(f"Sheet {i:02d}: {ink.upper()}, {paper}. Name line: Sheet {i:02d}", lines, columns=3))
    pages[0].save(out / "fill-sheets.pdf", "PDF", resolution=150, save_all=True, append_images=pages[1:])
