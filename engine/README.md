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
# print a sheet
.venv/bin/bubblelibre render templates/sample-quiz.json sample-quiz.pdf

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

## Status (milestone M0)

On synthetic photos (perspective, rotation, uneven light, shadows, blur, JPEG): 50 photos,
2,450 questions, 0 silent errors, every planted faint/double/erased mark flagged. This only
proves the pipeline. Real accuracy needs the photo corpus (ADR-0007).

On `--realism hard` photos (40 photos, seeds 1000–1039, mixed pen/pencil, `--hard` marks):
1,960 questions, **0 silent errors**, flag rate 7.6%. The same set had 25 silent errors before the
local-shift and ghost-band fixes, and 1 before glare compensation (synth-1030 q44: a planted faint
mark inside a glare spot, read as blank). The basic set (20 photos, seeds 2000–2019, mixed ink,
`--hard` marks) also has 0 silent errors.
