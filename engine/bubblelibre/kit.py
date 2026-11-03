"""Photo kit for the real-photo corpus (ADR-0007): a printable sheet, one page of fill instructions
per sheet copy, and the matching label files, so photos come back already labelled."""

from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from .layout import layout_sheet
from .render import render, save
from .synth import draw_mark, random_response
from .template import Template, from_dict

HAND_SHEETS = 1  # sheet 1 is shaded by hand (real graphite shine, a real eraser); the rest come printed
PEN_EVERY = 4    # every 4th sheet in pen (no faint or erased marks: pen can't do them)

GUIDE = """BubbleLibre photo kit

1. Print one copy of sheet.pdf and shade it by hand, in pencil, as the next page says.
   Write "Sheet 01" on the Name line. "faint" = press very lightly.
   "double" = fill both bubbles. "erase X, then mark Y" = fill X, erase it, then fill Y.
2. Print filled.pdf: sheets 02-{last}, already filled in. Photocopy one of them too
   (a copy has the same answers, so it keeps its sheet number).
3. For each sheet, record a 30-second video: move the phone slowly, tilt it,
   go near and far, through lamp light, window light and a shadow, flash on once.
   Keep all four black corner squares in view. Name it sNN-<phone>-<light>.mp4.
4. Turn videos into photos:  bubblelibre frames sNN-*.mp4 ../corpus
   (photos sNN-<phone>-<light>-f001.jpg ... are labelled by sNN.json automatically).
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


def draw_plan(t: Template, marks, dpi: int, rng: np.random.Generator) -> np.ndarray:
    """The blank sheet with a fill plan's marks drawn on, as the printer will print it."""
    img = render(t, dpi)
    for qid, r, c, kind in marks:
        draw_mark(img, t.question(qid).centers[r, c], t, dpi, kind, rng)
    return img


def extract_frames(video: str | Path, out: str | Path, every_s: float = 0.5) -> int:
    """Save one frame per `every_s` seconds as <video stem>-fNNN.jpg; returns how many."""
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    cap = cv2.VideoCapture(str(video))
    if not cap.isOpened():
        raise ValueError(f"cannot read video {video}")
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    step = max(int(round(every_s * fps)), 1)
    saved = i = 0
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        if i % step == 0:
            saved += 1
            cv2.imwrite(str(out / f"{Path(video).stem}-f{saved:03d}.jpg"), frame, [cv2.IMWRITE_JPEG_QUALITY, 92])
        i += 1
    cap.release()
    return saved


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

    guide = GUIDE.format(last=f"{count:02d}")
    (out / "KIT.md").write_text(guide)
    pages = [_page("How to use this kit", guide.splitlines()[2:])]
    printed = []
    rng = np.random.default_rng(seed)
    ink_rng = np.random.default_rng(seed + 1)  # separate stream, so labels don't depend on how marks are drawn
    for i in range(1, count + 1):
        ink = "pen" if i % PEN_EVERY == 0 else "pencil"
        labels, expect, marks, lines = fill_plan(t, rng, ink)
        hand = i <= HAND_SHEETS
        (out / f"s{i:02d}.json").write_text(json.dumps({"responses": labels, "expect_flags": sorted(expect),
                                                        "ink": ink, "marks": "hand" if hand else "printed"}, indent=1))
        if hand:
            pages.append(_page(f"Sheet {i:02d}: shade by hand in pencil. Name line: Sheet {i:02d}", lines, columns=3))
        else:
            img = draw_plan(t, marks, 300, ink_rng)
            nb, ppm = t.name_box, 300 / 25.4  # the sheet number goes on the Name line, like a student's name
            cv2.putText(img, f"Sheet {i:02d}", (int((nb.x + 15) * ppm), int((nb.y + nb.h - 1.5) * ppm)),
                        cv2.FONT_HERSHEY_SIMPLEX, 2, 60, 4, cv2.LINE_AA)
            printed.append(Image.fromarray(img).convert("L"))
    pages[0].save(out / "how-to.pdf", "PDF", resolution=150, save_all=True, append_images=pages[1:])
    if printed:
        printed[0].save(out / "filled.pdf", "PDF", resolution=300, save_all=True, append_images=printed[1:])
