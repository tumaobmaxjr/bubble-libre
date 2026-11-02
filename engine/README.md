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

# make labelled synthetic photos (--hard adds faint, double and erased marks)
.venv/bin/bubblelibre synth templates/sample-quiz.json corpus-synth/ --count 20 --hard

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

## Status (milestone M0)

On synthetic photos (perspective, rotation, uneven light, shadows, blur, JPEG): 50 photos,
2,450 questions, 0 silent errors, every planted faint/double/erased mark flagged. This only
proves the pipeline. Real accuracy needs the photo corpus (ADR-0007).
