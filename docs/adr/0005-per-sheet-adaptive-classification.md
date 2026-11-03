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
- **2026-11-03: first real photos (ADR-0007).** 15 videos of the 5-sheet photo kit, 900 frames at
  720p. Before: 695 silent errors. Causes: 3-marker alignment (ADR-0001), then bent pages and
  motion blur, where the per-question local shift snapped to the neighbouring bubble (shifts past
  2 mm are close to half the bubble spacing). Every frame with silent errors had at least 16% of its
  questions shifted 2 mm or more; 95% of clean frames had under 10%. A photo with 10% or more of
  its questions shifted 2 mm or more is now refused ("the sheet doesn't line up", `misaligned`).
  After: 0 silent errors, 51% of frames read (the rest are retakes: corner out of view, blur, bend).
  Synthetic 2.5 mm page bends, which used to read, are now refused; 2 mm bends still read exactly.
