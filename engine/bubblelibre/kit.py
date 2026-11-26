"""Photo kit for the real-photo corpus (ADR-0007): a printable sheet, one page of fill instructions
per sheet copy, and the matching label files, so photos come back already labelled."""

from __future__ import annotations

import json
import textwrap
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from .layout import layout_sheet
from .render import render, render_page, save
from .synth import draw_mark, random_response
from .template import Template, from_dict

HAND_SHEETS = (1,)  # sheet 1 is shaded by hand (real graphite shine, a real eraser); the rest come printed
HAND_HALVES = (1, 7)  # the half-page kit shades two by hand: 12 halves are two sets of the old 6
MIN_HALF_SHEETS = 12  # the guide's page numbers (cuts, photocopy, fit to page) assume at least 12 halves
GLARE_LIGHTS = ("shine", "window", "yellow")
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


def half_guide(count: int, uncut: int, glare: int, filled: list[int]) -> str:
    """KIT.md for a teacher: what to print, how to cut, how to film. `filled` are the sheet numbers on filled.pdf."""
    pg = lambda k: f"page {k} of filled.pdf (sheets {filled[2 * k - 2]:02d} and {filled[2 * k - 1]:02d})"  # noqa: E731
    last = (len(filled) + 1) // 2
    main = 3 * count + uncut
    fit = 2 * 3
    glare_videos = 2 * glare
    spare = (" The bottom half of the last half-sheet page is a blank spare. Set it aside; do not film it."
             if glare % 2 else "")
    lights = "".join(f"- g{i + 1:02d} and g{glare + i + 1:02d}: {GLARE_LIGHTS[i % len(GLARE_LIGHTS)]}\n"
                     for i in range(glare))
    return f"""# BubbleLibre half-page photo kit

This kit checks that the app reads answer sheets printed two to an A4 page and cut in half. Please read it once,
then print, cut and film. It takes about an evening. Never write real student names or IDs on the sheets.

## 1. Print

Use plain white A4 paper and the printer teachers use. In the print window choose **Actual size** (100%), never
"Fit to page". Print:

- `blank.pdf` (1 page): its two blank halves are sheets {HAND_HALVES[0]:02d} and {HAND_HALVES[1]:02d}. You shade these by hand
  with a pencil. `how-to.pdf` says what to shade on each. Write "Sheet {HAND_HALVES[0]:02d}" or "Sheet {HAND_HALVES[1]:02d}" on the Name line.
- `filled.pdf` ({last} pages): the other {len(filled)} sheets, already filled in.
- `uncut.pdf` ({uncut} pages): **Do not cut these.** The top half is filled in and the bottom half is blank.
- `glare.pdf` ({glare_videos} sheets): sheets for the glare check, see part 5.
- Print page {min(4, last)} of `filled.pdf` once more, this time with **Fit to page**. Its two halves are extra sheets.
- Photocopy page {last} of `filled.pdf` (any copier). Use the photocopy's halves as sheets {filled[-2]:02d} and
  {filled[-1]:02d} instead of the printed ones.

## 2. Cut

Cut each page in half along the dashed line ("Cut here"), except:

- {pg(1)}: cut about **4 mm above** the dashed line (a little high).
- {pg(2)}: cut about **4 mm below** the dashed line (a little low).
- {pg(3)}: do not use scissors. Fold the page on the dashed line and **tear** it.
- `uncut.pdf`: **Do not cut.**

The wrong cuts are on purpose: real teachers cut crooked.

## 3. Film the sheets

Use the Realme phone, video, 30 seconds per video. For each half sheet film three videos: under a **lamp**, near a
**window**, and in a **shadow**. Move slowly, tilt the phone, go near and far, turn the flash on once, and keep all
four black corner squares in view. Put the sheet on a table, and for a few videos on a dark desk.

Name each video `sNN-realme-<light>.mp4`, where NN is the number on the sheet's Name line and the light is
`lamp`, `window` or `shadow`. Example: `s05-realme-window.mp4`. For the Fit-to-page extra sheets use
`realmefit` instead of `realme` (`s09-realmefit-lamp.mp4`).

## 4. Film the uncut pages

For each page of `uncut.pdf`, one 30-second video under the lamp: 10 seconds with the whole page in view, 10
seconds close on the top half only, 10 seconds close on the bottom half only. Name them `uNN-realme-lamp.mp4`.

## 5. Glare

Glare is bright light that makes the paper shine. Print `glare.pdf`. Cut the {glare} half sheets (g01 to
g{glare:02d}) on the dashed line. The other {glare} sheets (g{glare + 1:02d} to g{glare_videos:02d}) are full pages: do not cut them. Each
has one very faint mark on purpose.{spare} Film each sheet once, 30 seconds, as in part 3, in the light below:

- **shine**: under a ceiling light or lamp, tilted until you see a bright shine on the paper.
- **window**: near a window, with the sun falling straight on the sheet.
- **yellow**: under a yellow (warm) light.

{lights}
Name them `gNN-realme-<light>.mp4`, for example `g01-realme-shine.mp4`.

## 6. Scan in the app

Use the test build of the app that shows "Sheets per A4 page" (ask the developer for it). The sheets above
are not used here: print new ones from the app.

- Make a new quiz: 20 questions, A to D, 6-digit student IDs, **2 per page**.
- Print it from the app at Actual size, {count // 2} pages, and cut each page in half.
- Fill in the {count} halves with pencil (any answers, any 6-digit ID). Number each half on the Name line and
  write its answers on paper.
- Turn on auto-capture and scan the {count} halves one after another, as a stack, once.
- Write down what the screen said for each half (saved, needs a check, or a card asking you to cut).

## How many videos

- Sheets: {count} sheets x 3 lights = {3 * count} videos
- Uncut pages: {uncut} videos
- That is the main check: **{main} videos**
- Fit-to-page extra sheets: 2 x 3 = {fit} videos
- Glare: {glare_videos} videos
- **Total: {main + fit + glare_videos} videos**

Send all the videos to the developer. Keep the sheets until they say the results are in.

## For the developer

`bubblelibre frames <videos> half/frames`, then
`bubblelibre eval half/frames half/template.json half/template-full.json`.
"""


def _stamp(img: np.ndarray, t: Template, text: str) -> np.ndarray:
    """The sheet's number on the Name line, like a student's name."""
    nb, ppm = t.name_box, 300 / 25.4
    cv2.putText(img, text, (int((nb.x + 15) * ppm), int((nb.y + nb.h - 1.5) * ppm)),
                cv2.FONT_HERSHEY_SIMPLEX, 2, 60, 4, cv2.LINE_AA)
    return img


def _pdf(images: list[np.ndarray], path: Path) -> None:
    pil = [Image.fromarray(i).convert("L") for i in images]
    pil[0].save(path, "PDF", resolution=300, save_all=True, append_images=pil[1:])


def _a4_pages(t: Template, imgs: list[np.ndarray]) -> list[np.ndarray]:
    """Cut sheets two to an A4 page (a spare blank copy fills an odd last page)."""
    return [render_page(t, 300, imgs[i:i + t.per_page]) for i in range(0, len(imgs), t.per_page)]


def _pdf_pages(pages: list[Image.Image], path: Path) -> None:
    pages[0].save(path, "PDF", resolution=150, save_all=True, append_images=pages[1:])


def _text_pages(text: str, per_page: int = 40) -> list[Image.Image]:
    """The guide as how-to pages: markdown marks dropped, long lines wrapped."""
    paras: list[str] = []
    for raw in text.replace("**", "").replace("`", "").splitlines():
        if paras and raw and paras[-1] and not raw.startswith(("- ", "#")) and not paras[-1].startswith("#"):
            paras[-1] += " " + raw.strip()  # the guide is hard-wrapped: rejoin, then wrap for the page
        else:
            paras.append(raw)
    lines = []
    for para in paras:
        lines += textwrap.wrap(para.lstrip("# "), 66, subsequent_indent="   ") or [""]
    return [_page("How to use this kit" if i == 0 else "How to use this kit (continued)", lines[i:i + per_page])
            for i in range(0, len(lines), per_page)]


def _write_label(out: Path, name: str, label: dict) -> None:
    (out / f"{name}.json").write_text(json.dumps(label, indent=1))


def write_kit(spec_path: str | Path, out: str | Path, count: int, seed: int, uncut: int = 0, glare: int = 0) -> None:
    """A one-page-per-sheet kit (per_page 1) or the half-page kit. `uncut` pages and `glare` sheets per paper size
    (half and full page) only come with a multi-up spec."""
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    spec = json.loads(Path(spec_path).read_text())
    doc = layout_sheet(spec)
    t = from_dict(doc)
    multi = t.per_page > 1
    if not multi and (uncut or glare):
        raise ValueError("--uncut and --glare need a multi-up spec (per_page 2)")
    if multi and count < MIN_HALF_SHEETS:
        raise ValueError(f"a half-page kit needs --count {MIN_HALF_SHEETS} or more")
    (out / "template.json").write_text(json.dumps(doc, indent=1, ensure_ascii=False))
    save(render_page(t, 300) if multi else render(t, 300), out / ("blank.pdf" if multi else "sheet.pdf"))

    hand_sheets = HAND_HALVES if multi else HAND_SHEETS
    pages_of_filled = [n for n in range(1, count + 1) if n not in hand_sheets]
    guide = half_guide(count, uncut, glare, pages_of_filled) if multi else GUIDE.format(last=f"{count:02d}")
    (out / "KIT.md").write_text(guide)
    pages = _text_pages(guide) if multi else [_page("How to use this kit", guide.splitlines()[2:])]
    printed = []
    rng = np.random.default_rng(seed)
    ink_rng = np.random.default_rng(seed + 1)  # separate stream, so labels don't depend on how marks are drawn
    for i in range(1, count + 1):
        ink = "pen" if i % PEN_EVERY == 0 else "pencil"
        labels, expect, marks, lines = fill_plan(t, rng, ink)
        hand = i in hand_sheets
        _write_label(out, f"s{i:02d}", {"responses": labels, "expect_flags": sorted(expect),
                                        "ink": ink, "marks": "hand" if hand else "printed"})
        if hand:
            pages.append(_page(f"Sheet {i:02d}: shade by hand in pencil. Name line: Sheet {i:02d}", lines, columns=3))
        else:
            printed.append(_stamp(draw_plan(t, marks, 300, ink_rng), t, f"Sheet {i:02d}"))
    _pdf_pages(pages, out / "how-to.pdf")
    if printed:
        _pdf(_a4_pages(t, printed) if multi else printed, out / "filled.pdf")
    if not multi:
        return

    blank = {"responses": {q.id: None for q in t.questions}, "expect_flags": []}
    tops = []
    for i in range(1, uncut + 1):  # an uncut page: the top copy filled, the bottom one left blank
        labels, expect, marks, _ = fill_plan(t, rng)
        _write_label(out, f"u{i:02d}", {"copies": [{"responses": labels, "expect_flags": sorted(expect)}, blank]})
        tops.append([_stamp(draw_plan(t, marks, 300, ink_rng), t, f"Uncut {i:02d}")])
    if tops:
        _pdf([render_page(t, 300, top) for top in tops], out / "uncut.pdf")
    if glare:
        _write_glare(out, spec, t, glare, rng, ink_rng)


def _write_glare(out: Path, spec: dict, half: Template, n: int, rng, ink_rng) -> None:
    """g01..gNN half sheets then gN+1..g2N full-page twins of the same quiz, each labelled with its light."""
    full_doc = layout_sheet({k: v for k, v in {**spec, "id": spec["id"] + 1}.items() if k != "per_page"})
    (out / "template-full.json").write_text(json.dumps(full_doc, indent=1, ensure_ascii=False))
    full = from_dict(full_doc)
    halves, fulls = [], []
    for i in range(2 * n):
        t = half if i < n else full
        labels, expect, marks, _ = fill_plan(t, rng)
        _write_label(out, f"g{i + 1:02d}", {"responses": labels, "expect_flags": sorted(expect), "ink": "pencil",
                                            "light": GLARE_LIGHTS[i % n % len(GLARE_LIGHTS)]})
        (halves if i < n else fulls).append(_stamp(draw_plan(t, marks, 300, ink_rng), t, f"Glare {i + 1:02d}"))
    _pdf(_a4_pages(half, halves) + fulls, out / "glare.pdf")
