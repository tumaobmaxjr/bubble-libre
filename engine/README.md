# BubbleLibre reference engine

The Python + OpenCV implementation of the scan pipeline (ADR-0002). It renders printable sheets
from templates, reads photos of filled sheets, scores them against an answer key, and measures
accuracy over a labelled corpus. The C++ engine for the mobile app will be ported from this one.

## Setup

```sh
cd engine
python3 -m venv .venv
.venv/bin/pip install -e '.[dev]'
```

## Commands

```sh
# lay out a sheet from a quiz spec (sections), then print it
.venv/bin/bubblelibre layout sheets/50-abcd.json my-quiz.json
.venv/bin/bubblelibre render my-quiz.json my-quiz.pdf

# make an answer key by scanning a sheet filled with the right answers
.venv/bin/bubblelibre scan my-quiz.json key-sheet.jpg --make-key keys/my-quiz.json

# read photos, score them, export CSV, and write debug overlays
.venv/bin/bubblelibre scan templates/sample-quiz.json photo1.jpg photo2.jpg \
    --key keys/sample-quiz.json --csv results.csv --debug debug/

# make labelled synthetic photos (--hard adds faint, double and erased marks;
# --ink mixed picks pen or pencil per photo; --realism hard adds the distortions below)
.venv/bin/bubblelibre synth templates/sample-quiz.json corpus-synth/ --count 40 --hard --ink mixed --realism hard

# measure accuracy over a labelled folder (exit code 1 if any silent error)
.venv/bin/bubblelibre eval corpus-synth/ templates/sample-quiz.json

# tests
.venv/bin/pytest
```

In the debug overlay, green = mark, orange = uncertain, blue = faint trace (possible erasure),
and a red box = flagged question.

## Layout

| File | What it does |
|---|---|
| `bubblelibre/template.py` | Template JSON format (v1), block → question expansion, layout validation |
| `bubblelibre/render.py` | Template → printable sheet (PNG/PDF) with ArUco markers |
| `bubblelibre/scan.py` | Markers → alignment → lighting → local shift → fill scores → thresholds → read rules |
| `bubblelibre/grade.py` | Answer keys and scoring rules |
| `bubblelibre/synth.py` | Synthetic filled sheets and fake phone photos, for tests |
| `bubblelibre/evaluate.py` | Accuracy harness: read rate, flag rate, silent errors |
| `bubblelibre/layout.py` | Quiz spec (sections) → template with every bubble placed; `LayoutError` if it does not fit one page |
| `sheets/` | Ready-made quiz specs: 20 A–D, 50 A–D, 10 True/False + 20 A–D |
| `templates/` | Sample template covering every answer type |
| `keys/` | Answer keys (one per template and key version) |

## Realism levels

`bubblelibre synth --realism {basic,hard}` sets how far the fake phone photos are from a clean
planar shot. `basic` (the default, used by the unit tests) is a perspective warp, rotation, uneven
light, a shadow, blur, noise and JPEG. `hard` adds four distortions on every photo:

| Distortion | Hard range | Why it is plausible |
|---|---|---|
| Page curl | mid-page deviation 1.5–2.5 mm, zero at the edges, either axis | a loose sheet on a desk |
| Lens | residual radial distortion ±0.02 | what remains after the phone corrects it |
| Far phone | sheet covers 1100–1400 px in the photo | a phone 2–3 m away, or a downscaled chat copy |
| Glare | a specular spot, +60–140 grey levels, on half the photos | a flash or a window |

Curl and lens are applied with `photograph(..., realism=..., distortion=Distortion(...))`, so each
can be set on its own. Each label file records the ink and the distortion it was made with.

## Quiz spec format

```json
{"id": 7, "name": "Math Quiz 3", "paper": "a4", "student_id_digits": 6,
 "sections": [{"type": "options", "options": 4, "count": 20},
              {"type": "true_false", "count": 10},
              {"type": "numerical", "digits": 3}]}
```

`paper` is `a4` (default) or `letter`; `student_id_digits` is 4–12 (default 6). Section types:
`options`, `true_false`, `multi_select`, `ordinal_scale` (with `count`), and `numerical`, `matrix`,
`ranking` (one question each). Questions are numbered `q1, q2, …` in section order.

## Scores

A student with an unchecked flag on a scored question gets no score: `status` is `needs review`
in the JSON and CSV output, and the score cell is empty. A photo is refused with "retake it" when more than 40% of its questions (and at least 5) have
unclear marks (`ambiguous` or `low_contrast`). Double marks, erasures and blanks are problems on the
paper, so they are flagged for the teacher instead. A photo showing the same marker twice (two
sheets) is refused too.

## Status (milestone M0)

On synthetic photos (perspective, rotation, uneven light, shadows, blur, JPEG): 50 photos,
2,450 questions, 0 silent errors, every planted faint/double/erased mark flagged. This only
proves the pipeline. Real accuracy needs the photo corpus (ADR-0007).

On `--realism hard` photos (40 photos, seeds 1000–1039, mixed pen/pencil, `--hard` marks):
1,960 questions, **0 silent errors**, flag rate 7.6%. The same set had 25 silent errors before the
local-shift and ghost-band fixes, and 1 before glare compensation (synth-1030 q44: a planted faint
mark inside a glare spot, read as blank). The basic set (20 photos, seeds 2000–2019, mixed ink,
`--hard` marks) also has 0 silent errors.

Engine v1 additions (2026-11-03), `--realism hard`, `--hard` marks, mixed ink: sample template
(40 photos, seeds 1000–1039) 0 silent errors, flag rate 7.1%; laid-out 50-question sheet (40 photos,
seeds 3000–3039) 0 silent errors, flag rate 9.9%, 1 photo refused for a retake (synth-3012: glare 135
on a 1,209 px sheet). Known open case: an evenly washed-out sheet (see ADR-0005 notes).

Clipped glare (2026-11-26): those 40-photo sets were too small to see a rate of about 1 silent error in 300
hard photos. On 3,000 `--realism hard` photos at 200 dpi (half sheet and format 1) a faint mark clipped to paper
white by a glare spot read as blank 10 times. Questions on a clipped highlight are now flagged `low_contrast`
(ADR-0005 notes): 0 silent errors on the same 3,000 photos, at a cost of 4-7 points of read rate on that hard
set (more glare retakes). The real corpus (900 frames) is unchanged: 51.8% read, 0 silent errors.
The ceiling is the brightest colour channel's (robust to white balance), and a sheet counts as evenly white, with
nothing flagged, only when its markers stay black and its margins are clipped too: glare over the whole sheet or
centred on the questions is refused, not read. The ceiling is the clipped plateau (not JPEG overshoot above it), and
an overexposed photo (a gain: markers stay black, margins clip) is not a white sheet either, because its outlines'
grey edges are lifted. 0 silent errors on the 3,000 photos, 1,600 warm- and cool-tinted ones and 600 overexposed ones.
