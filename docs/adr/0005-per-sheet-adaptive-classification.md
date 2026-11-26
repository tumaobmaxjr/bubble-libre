# ADR-0005: Classify marks relative to the sheet, flag rather than guess

**Status:** Accepted · **Date:** 2026-11-03

## Context

A fixed darkness threshold fails across pencils, pens, printers, paper and lighting: a faint
pencil mark on one sheet can be lighter than the printed outline of an empty bubble on another.

## Decision

1. After alignment, lighting is flattened (divide by a blurred background estimate).
2. Each bubble gets a **fill score** in [0, 1]: the darkness of its interior relative to the
   paper around it.
3. Thresholds are computed **per sheet** from that sheet's own fill scores (the gap between the
   "empty" and "filled" clusters), with sane absolute limits.
4. Any bubble whose fill score falls in the uncertain band between the clusters, and any read
   rule violation, becomes a **flag** with a reason (`ambiguous`, `multiple`, `blank`,
   `erased`, `invalid_rank`, `low_contrast`) and the bubbles involved.
5. The engine never silently resolves a flag. The teacher confirms it.

## Consequences

- The headline accuracy metric is **silent errors**: wrong readings that were *not* flagged.
  The target is zero; a higher flag rate is an acceptable price.
- Teachers see a short review list instead of re-checking every sheet.

## Notes

- **2026-11-03:** a faint mark whose fill score falls in the ghost band (between the empty
  cluster and the uncertain band) with no other mark on the question is now flagged `ambiguous`,
  not read as blank. Shading that is not a mark is still read as blank. The per-sheet thresholds
  themselves are unchanged.
- **2026-11-03:** glare and overexposure add light on top of the paper, so they lower contrast
  locally and per-sheet thresholds alone cannot compensate. Every printed bubble outline is a
  local contrast reference: each question's fill scores are scaled up by the sheet's typical
  outline darkness divided by that question's outline darkness (boost only, at most 2.5×, so it
  can never hide a mark). A question whose outlines are below 40% of the typical darkness is
  flagged `low_contrast`. On the `--realism hard` set this removed the last silent error.
- **2026-11-03:** a photo with more than 40% of its questions (and at least 5) flagged `ambiguous`
  or `low_contrast` is refused with "retake it" (`ScanError`) instead of being read. Only these
  photo problems count: double marks, erasures and blanks are on the paper and a retake cannot fix
  them. Reason: on such a photo a mark lost entirely, for example
  clipped by glare, looks like a confident blank. On synthetic sets normal photos stay at or below
  22% flagged. Known open case: a sheet washed out *evenly* has no local contrast reference and can
  still read a faded mark as blank (`test_evenly_washed_out_sheet_never_silently_blank`, strict
  xfail); calibrating this needs real photocopies and overexposed photos (ADR-0007).
- **2026-11-26: clipped glare highlights.** Strong glare can clip a faint pencil mark to paper white: its pixels
  equal an empty bubble's, while the black outlines keep their contrast (0.84, above `LOW_CONTRAST`), so neither the
  outline boost nor the retake rule saw it, and the mark read as a confident blank. On `--realism hard` synth at 200 dpi
  (2000×1500, 3,000 photos: half sheet seeds 1 and 2, format 1 50q seed 1 and 20q seed 2) this gave 10 silent errors,
  every one a planted faint mark at glare above 120. A question is now also flagged `low_contrast`, so it counts
  toward the retake rule, when more than 20% (`MAX_CLIPPED`) of its bubble-inside pixels are within 6 grey levels
  (`CLIP_LEVELS`) of the photo's brightest pixel. The ceiling is relative, not 255: synth clips at ~249 grey under its
  warm tint, with JPEG overshoot to 254, and a phone may expose white paper near 250. The 10 failing questions had
  61-99% of pixels there; on the 900 real corpus frames no question had more than 1.4%. After: 0 silent errors on the
  synth sets; read rate 89.2→85.2% and 92.3→87.2% (half), 80.0→75.8% (50q), 86.8→80.2% (20q): photos with a blown spot
  over many questions are now retakes. The real corpus is unchanged: 51.8% read, flag rate 5.19%, 0 silent errors.
  When every question is at the ceiling the sheet is white all over (a flatbed scan, a clean render), not under a
  local highlight, and marks there keep their darkness, so nothing is flagged; without this, clean renders were
  refused. Synth glare covered up to 95% of a sheet's questions, never all (0 of 3,000), but a highlight over every
  question would now go unflagged: it joins the evenly washed-out sheet as a known open case. The rule also does not
  fire when something outside the sheet is brighter than the clipped paper (a lamp at 255 over paper clipped to a
  tinted 249): such a photo is no worse than before.
- **2026-11-03: first real photos (ADR-0007).** 15 videos of the 5-sheet photo kit, 900 frames at
  720p. Before: 695 silent errors. Causes: 3-marker alignment (ADR-0001), then bent pages and
  motion blur, where the per-question local shift snapped to the neighbouring bubble (shifts past
  2 mm are close to half the bubble spacing). Every frame with silent errors had at least 16% of its
  questions shifted 2 mm or more; 95% of clean frames had under 10%. A photo with 10% or more of
  its questions shifted 2 mm or more is now refused ("the sheet doesn't line up", `misaligned`).
  After: 0 silent errors, 51% of frames read (the rest are retakes: corner out of view, blur, bend).
  Synthetic 2.5 mm page bends, which used to read, are now refused; 2 mm bends still read exactly.
- **2026-11-03: auto-capture gate (`app/lib/engine/phone/capture_gate.dart`).** The camera takes the
  photo itself once 4 markers are found in 3 consecutive preview frames, fed one per 0.5 s
  (`CaptureGate.frameInterval`), with no marker corner moving more than 1.5% of the frame's long side
  between them and sharpness (Laplacian variance) at least 150 in all three. Calibrated on the 15 corpus
  videos (900 frames, downscaled to 360×640 like a preview, uncompressed): the gate fires in 12 videos, once on a
  frame the reference refuses (`s02-…-shadow` f025; the phone engine then asks for a retake), and
  never on a silent error (the corpus has none since the `misaligned` refusal). The planned 1%
  movement fired in only 7 videos. 2 frames instead of 3 also fired in `s04-…-shadow`, but fired on
  4 refused frames in 4 videos. A refused fire costs a retake; a silent error would cost a wrong
  grade, so the gate leans to waiting. `s04-…-shadow` (7 of 60 frames read) never fires and is
  kept in the test fixtures as the hard negative.
- **2026-11-04: the gate re-arms only once the sheet has left.** Re-arming on any frame with fewer
  than 4 markers captured one sheet up to 3 times: marker detection flickers 4, 3, 4 on a sheet that
  stays (22 fires in the 15 videos, each showing one sheet; 3 in `s01-…-window`, `s04-…-window` and
  `s01-…-lamp`). The gate now re-arms after 5 frames in a row (2.5 s) with no marker at all. In the
  corpus a sheet that stays loses every marker for up to 4 frames (`s01-…-shadow`); re-arming after
  2 such frames already gave one fire per video, 1 such frame gave a second fire in
  `s02-…-shadow`. Now: 12 fires in 15 videos, exactly one in each of the 12 that fire, the same
  one on a refused frame (`s02-…-shadow` f025, a retake) and 0 silent errors. The cost: between
  sheets the camera must see no corner square for 2.5 s; on a real stack this is untested.
- **2026-11-04: no stack re-arm yet; the gate is uncalibrated for stacks.** Lifting the top sheet of a
  stack shows the next sheet's markers at once, so the 2.5 s without markers never comes. Tried a second
  re-arm path: after a fire, a frame with fewer than 4 markers, then a 4-marker frame whose corners moved
  far from the corners at the fire. Simulated on the 15 corpus videos (each one sheet, so every second
  fire is a duplicate): with the largest same-marker corner move, 5 × `maxMoveFraction` of the long side
  (48 px) gave 20 fires with duplicates in 7 videos, 10× in 6, 15× in 3, 18× in 1
  (`s01-…-window` f026, f055); only from 19.5× (187 px, 29% of the long side) none. With the mean
  corner move: 5× in 7 videos, 10× in 3, 13× in 1, none from 14× (134 px, 21%). The hand drifts that
  far while holding one sheet, and a stack's next sheet lies about where the last one did, so a move
  threshold that adds no duplicate would almost never re-arm on a stack: not added. Likely fix, pending
  a real stack video: re-arm when the sheet's content changes (compare the aligned bubble area of the
  current steady frame with the one at the fire).
