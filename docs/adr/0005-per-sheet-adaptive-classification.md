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
- **2026-11-03:** glare adds light on top of the paper (overexposure is a gain instead: see the 2026-11-26 notes), so it lowers contrast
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
  Review fixes (same day): the brightest pixel is taken on the brightest colour channel (`brightest_channel`), not
  grey, and the share is measured there too. Under a warm white balance (synth B ×0.75) the grey of clipped paper falls
  to ~230 while red stays at 255, so a grey ceiling missed the plateau and the 10 silent errors came back; the red
  channel is clipped whatever the tint (a cool tint keeps blue or green at the top instead). The old exception "every
  question clipped: white sheet, flag nothing" also read glare over the whole sheet, or a spot centred on the
  questions, silently. It is replaced by `white_sheet`: nothing is flagged only when the markers stay black (median over
  the 4 markers of their darkest tenth ≤ 40, `BLACK_INK`: light added over ink lifts it) and at least 90%
  (`WHITE_MARGIN`) of the paper outside the questions and markers is also within the clip band (a spot leaves the
  margins darker). Clean renders and app PDFs still read. Attacks (half and 50q, uniform lift +80..150, centred spot
  σ 0.2-0.3 of the sheet, tints B ×0.92/0.85/0.75 and cool): 0 silent, all refused; the previous rule had 1-39 silent
  per photo. Synth sweep after (read %, silent): std tint half 84.4 (seed 1) and 86.1 (seed 2), 50q 74.6, 20q 79.0,
  0 silent on 3,000 photos; warm B ×0.75 half 89.0→84.8 and 50q 80.0→74.6, silent 1+3→0 (1,000 photos); cool B ×0.88
  half 90.0→85.7 and 50q 78.7→73.7, silent 1+2→0 (600 photos). Real corpus unchanged: 51.8% read, flag 5.19%, 0
  silent. Open: the synth tint is applied after clipping (a real camera's white balance runs before its tone curve);
  the corpus has no glare frames; `--realism hard` does not randomise the tint.
  Second review fixes (2026-11-27): (1) with a 6-level band under red at 255, paper bright but never clipped
  (pre-tint 249-254, around a glare spot) counted as clipped, and 2 multi-up tests lost reads (hard-5 read 4 of 5,
  the sloppy cut 65 of 80). The ceiling is now the clipped plateau (`plateau`: the most common of the photo's top 7
  values, since JPEG overshoot scatters pixels up to ~5 levels above a grey plateau at 250) and the band is 3 levels
  (`CLIP_LEVELS`). (2) Overexposure is a gain, not light on top: black markers stay black and the margins clip, so
  `white_sheet` certified overexposed photos (×1.3-3) and their clipped faint marks read silently (half ×2.0 with
  glare: 11 silent; 50q ×3.0: 42). A white sheet now also needs the bubble outlines' median ring grey ≤ 180
  (`MID_TONE`): renders measure ≤ 163, app PDFs ~129, gained photos ≥ 189. Exposure sweep (seed 5, 60 photos per
  cell, gain before blur), silent at ×1.0/1.3/1.6/2.0/2.5: half 0/0/5/55/121 → 0 everywhere, 50q 0/0/14/36/102 → 0
  everywhere (a gained photo is refused). Synth sweep (read %, 0dc027f → now, all 0 silent): std half 84.4→85.0 and
  86.1→86.9, 50q 74.6→75.2, 20q 79.0→79.8; warm half 84.8→85.2, 50q 74.6→75.0; cool half 85.7→86.0, 50q 73.7→74.7.
  Real corpus unchanged: 51.8% read, flag 5.19%, 0 silent (largest clipped share of a question 0.040). Open: a real
  phone photo whose paper clips at 255 with soft outlines (ring grey > 180) is refused for a retake even when its
  faint marks survived; no real frame in the corpus does this.
- **2026-12-05: photocopies (Task 10 paper gate, ADR-0009).** The open "evenly washed-out sheet" case above, now
  on real paper. Kit sheets 11 and 12 are the halves of a *photocopied* page of filled.pdf. On 7 Realme frames of sheet
  11 (`s11-realme-lamp` f001, f002, f006, f009, f010, f027, 400×720, and `s11-realme-shadow` f027, 720×1280), the
  planted very faint q15 mark read as a confident blank. Cause: the copier lightened all the printed ink and dropped
  light grey disproportionately. The markers' printed black (`marker_ink`: median over the 4 markers of the 90th
  percentile of the darkness map in each square) measures 0.39-0.52 on those frames. Printed sheets are not always
  darker: on read frames of the full-page corpus it is median 0.75, min 0.62; on the 1,320 read frames of ordinary
  printed half sheets (not s11/s12) median 0.68, p5 0.55, min 0.49, with 204 (15.5%) under 0.6 (window light 168,
  yellow 34, lamp 2) and 505 (38%) under 0.65 (window 389 of 457 window frames, lamp 58, yellow 58). The 174 read
  frames of the copy measure median 0.51, max 0.71. So the measure detects dim window light and overexposure as much
  as copies. The planted very faint
  marks score 0.14-0.21 on every printed sheet (≥ 0.20 of the empty-to-mark gap), but q15 on the copy scored
  0.077-0.12, at 0.05-0.25 of the gap. That is inside the empty bubbles' own noise (sheet 11: empty p99 0.081, max
  0.105-0.13; row excess over the row's other bubbles 0.017 against an empty p99 of 0.023). On `s11-realme-shadow` f027
  the true D (0.079) is lighter than the empty A (0.082). It sat under `ghost` (0.09-0.11), so no flag. Sheet 12 (same
  copy, pen, no very faint mark) and q6 on sheet 11 (a light mark, not a very faint one) read correctly. No fill-score
  band can separate such a mark from paper without flagging empty bubbles on every sheet, so the fix acts on the
  sheet: when `marker_ink` < 0.65 (`WASHED_INK`), every answer read as blank, or with a blank row, is flagged
  `faded`. The teacher sees "The print looks faded. Retake in better light, or check the blank answers." on the check
  screen and on the scan card, not "Nothing is marked". `faded` is not a photo reason, so it never forces a retake,
  and it only adds flags, so it cannot add a silent error. On sheet 11 every read frame with q15 under `ghost` had ink
  ≤ 0.519; frames darker than that had q15 above `ghost`, but some by only 0.005-0.018 up to ink 0.613, so a slightly
  fainter copied mark at 0.61-0.62 could slip under it. The threshold was set at 0.6 first and raised to 0.65 for
  margin; the owner accepted the cost: every blank on a print filmed in dim window light or overexposed is checked.
  Results (`bubblelibre eval`): half kit 2,180 frames, silent 7 → 0, read 62.11% (unchanged), flag rate 12.81% →
  13.72% at 0.6 → 14.55% at 0.65 (glare group 13.91% → 15.07% → 15.88%, 0 silent throughout); full-page corpus 900
  frames: 0 silent, read 51.78% unchanged, flag 5.19% at 0.6 (no frame under it) → 5.54% at 0.65 (35 window
  frames). The two engines agree on `marker_ink` to 1e-5 either side of 0.65 (`app/test/fixtures/photocopy/near`). Regression fixture: the 7 frames in `app/test/fixtures/photocopy/`
  (`engine/tests/test_photocopy.py`, `app/test/engine/photocopy_test.dart`). Still open: a faint mark lost to fading
  of the questions' area alone while the markers stay black (`test_evenly_washed_out_sheet_never_silently_blank`,
  still a strict xfail); a copy whose black stays black while its light grey drops (a copier on a dark setting, or a
  phone's HDR or sharpening) keeps `marker_ink` at 0.65 or above, so a faint mark lost there is still a silent
  blank, as in that xfail; glare on one marker, shadow, motion blur and overexposure only lower the measure, which
  only adds flags; a printer low on toner looks like a copy and gets the same `faded` flags; in real use students
  mark the copy in pencil, so their marks are not copied, and only the printed ink is light.
- **2026-12-06: multi-select silent errors (sheet-100 review).** Three causes, all older than sheet-100, all on
  multi-select rows, which have no one-per-row check to fall back on:
  1. *A fully shaded row snapped onto paper.* The shift search's ring kernel weighed a bubble's inside against its
     outline. Once photo blur closes the light gap between a mark and its outline, a shaded bubble scores negative
     at its true place (classic multi-select sheet, photo 29, q4: -164 there, +244 at the 3 mm search edge), so any
     outline edge nearby wins and `1.15 × centre` is no bar at all. q4 snapped (16, -23) px, every bubble scored ≤
     0.05 and [A, B, C, D] read as a confident []. The kernel now sets the inside to zero and sets the ring against
     the paper just outside it: q4 finds (-10, 0) like its neighbours. Nothing flagged the snap: `misaligned` counts
     far shifts over the whole page (10%), and the read rules see only scores. So any question shifted ≥ 2 mm
     (`FAR_SHIFT_MM`) is now also read unshifted, and flagged `ambiguous` when the two reads differ.
  2. *A pen line through a blank bubble read as a mark.* The fill score is a mean, and a 0.8 mm line across the
     inner disk can pass `high` (classic sheet, photo 22, q39: A 0.426 against high 0.419; ['A', 'B'] read for
     ['B']). Its 25th percentile stays paper (0.135, low 0.24); a shaded B's is 0.64. Now, a bubble at or above
     `high` whose 25th percentile is under `low` scores unsure (`solid_marks`), so it is flagged. On every
     third/sixth read corpus frame (14,858 marks) no real mark has its 25th percentile under `low`; the closest is
     0.08 of the low-high gap above it (s07, window light).
  3. *A shaded bubble under glare sank to a ghost.* Classic multi-select hard synth, photo 64, q23: B at 0.11 (ghost
     0.10, low 0.20, outline contrast 0.52) read [A, C, D] for [A, B, C, D]. One-per-row questions flag a ghost;
     multi-select ignored it. It now flags it too.
  Results, before → after (`bubblelibre eval`, 0 silent throughout): full-page corpus 900 frames, read 52.33% both,
  flag 5.52% → 5.93% (the far-shift check: 91 flags in 471 read frames; the shape check: 1 bubble); half kit 2,180
  frames, read 65.78% both, flag 14.54% → 14.57% (glare group 15.77% → 16.17%). Synthetic hard evals (seed [3, k],
  120 photos each), silent before → after, read, flag: 100 A-D 6d 0 → 0, 78.3% both, 12.2% → 12.5%; 100 A-D 12d
  0 → 0, 64.2% both, 12.6% → 13.4%; 90 A-E 4d 0 → 0, 78.3% both, 13.5% → 14.0%; mixed 82 (20 T/F, 40 A-D, 22
  multi-select) 1 → 0, 80.0% both, 10.1% → 11.0%; Letter 92 A-D 12d 0 → 0, 82.5% → 81.7% (one page with a 2 mm
  bend now has 10 of 93 shifts at 2 mm, not 9, and is refused as misaligned), 13.8% → 14.2%; 88 A-D 12d 0 → 0,
  75.8% both, 13.2% → 13.6%; 60 multi-select 6d 2 → 0, 75.8% → 75.0%, 3.7% → 4.3%. The review's repros: every third
  row fully shaded (40 photos) 1 → 0; a pen line from a column-1 mark through a column-2 bubble (60 photos) 1 → 0,
  flag 6.6% → 7.6%. Tests: `test_fully_marked_row_keeps_its_place`, `test_pen_line_through_a_blank_bubble_is_not_a_mark`,
  `test_far_shift_that_changes_the_read_is_flagged`, `test_faint_trace_in_a_multi_select_row_is_flagged`; phone
  parity photo `synth-2200-strokes`. Untested: two crossing lines (an X) or a thick tick may cover more than
  three quarters of a bubble and pass as a mark; a single-choice row then still has its one-per-row check, a
  multi-select row has not.
  *Review, 2026-12-07.* The far-shift check compared values only, and an unsure row reads None like a blank: a
  row snapped onto paper read a clean None while in place it held a 0.33 mark (low 0.23, high 0.40), and stayed a
  sure blank. A far-shifted question is now also flagged when its in-place read is flagged
  (`test_far_shift_onto_paper_is_flagged_when_the_row_in_place_is_unsure`); full page flag 5.93% → 5.95%, half kit
  14.57% both, 0 silent, read rates unchanged. The new kernel moves 0.06% of real single-choice shifts by more
  than 0.5 mm and no ID shift, and fits neighbours as well as the old one. Found then, older than sheet-100: a
  bubble circled inside its outline read as a sure blank (fixed below, 2026-12-07).
- **2026-12-07: circled, not shaded.** Students often circle a letter instead of shading it. Fill scores sample the
  inner 60% of the radius (`CORE`, 1.35 mm of a 4.5 mm bubble) to keep the printed outline out, so a ring drawn
  between 1.35 mm and the outline (2.13 mm) left that disk paper and read as a sure blank on single-choice,
  multi-select and ID rows alike (an ID circle in the last column dropped the digit: "12345" for "123457"). Now each
  bubble also gets a ring score, the mean darkness of the band from `CORE` to 0.9 of the radius (`RING`), and
  `circled` marks a cell whose middle is under `low` while its ring is at least 0.25 (`CIRCLED`) of the sheet's
  empty-to-mark gap darker than the median ring of the sheet's empty bubbles. The outline bleeds into that band
  (more under blur), but alike on every empty bubble, so the sheet's own empties are the base and the bar stays
  per-sheet. A question with such a cell and no other flag is flagged `circled`; it only adds flags, so it cannot
  add a silent error, and it never forces a retake. The check screen says "B looks circled, not shaded. Which did
  Ana mean?". The bar: on every second full-page and every third half-kit frame (756 read frames, 22,956
  questions), empty bubbles' ring scores reach 0.42 of the gap, and questions not already flagged would gain a
  flag at 0.25 in 19 cases (0.08%), at 0.35 in 2, at 0.4 in none. Synthetic circles under `--realism hard`
  (radius 1.5-2.05 mm, 0.25-0.8 mm wide, grey 30-125, 185 with a blank middle) score 0.06-1.5, p5 0.32: 59 under
  0.5, 6 under 0.25. Results, before → after: circles in empty bubbles (sample quiz, 40 hard photos, 87 rows) 29
  silent → 1; shaded around a 1-2.5 mm white middle 0 → 0 (those leave enough of the middle dark to be unsure);
  full-page corpus 900 frames, read 52.33% both, flag 5.95% → 5.99%, 0 silent; half kit 2,180 frames, read 65.78%
  both, flag 14.57% → 14.67% (glare 16.17% → 16.44%), 0 silent; synthetic hard evals (seed [3, k], 120 photos),
  0 silent throughout, read unchanged, flag 100 A-D 6d 12.63% → 12.66%, 100 A-D 12d 13.65% → 13.75%, 90 A-E 4d
  13.99% → 14.04%, mixed 82 10.79% → 10.87%, Letter 92 A-D 12d 14.38% → 14.60%, 88 A-D 12d 13.43% → 13.52%, 60
  multi-select 6d 4.34% → 4.54%. Tests: `test_circled_or_unshaded_mark_is_never_a_sure_blank` (thin, thick, light and
  near-the-outline rings, donuts with 1-2.5 mm middles, a cross, a tick; single, multi-select and ID rows),
  `test_circled_bubble_says_so`; phone parity photo `synth-2200-strokes` now also carries circles. Still open: a
  ring hugging the outline (radius ≥ 1.98 mm) in light pencil merges with the blurred outline and can stay under
  the bar (the 6 synthetic misses, 1 silent row); a circle drawn around the outside of the outline is not looked
  for. A cross or a tick that covers the middle reads as a mark or flags as unsure, as before: whether a cross
  means "this one" or "not this one" is the teacher's call.
- **2026-12-07: review of the circled flag; X and check marks (owner's decisions).** The owner decided: (1) the
  circled copy stays "B looks circled, not shaded. Which did Ana mean?"; (2) an X or a check inside a bubble is always
  flagged for the teacher to decide, never read as a mark on its own (an X can mean "not this one"). The review
  re-ran both corpora (full page read 52.33%, flag 5.99%, half kit 65.78%, 14.67%, 0 silent: as claimed) and measured
  on synthetic `--realism hard` photos of the sample quiz (single-choice rows, real pencil marks elsewhere; 20 photos
  per kind, 8 marks each): a wide-pen X read as a sure mark in 86 of 136 read rows and a tick in 28 of 104; a loop
  drawn round the outside of the outline (radius 2.35-3.2 mm) read as a sure blank in 112 of 112; a light ring hugging
  the outline (radius 1.95-2.2 mm, grey 70-125) in 71 of 112. Fixes: (a) `solid_marks` also counts as a line a cell
  whose quarter is under `STROKE` (0.5) of its own ink (90th percentile) or whose inside (`CROSS`, 0.25-0.6 of the
  radius) has a sector under `TICK` (0.3) of its darkest one (`sector_scores`, 12 sectors); a question whose only
  unsure cells are such lines is flagged `stroke` ("B has an X or a check, not shading. Which did Ana mean?"), its
  suggestion leaving the lines out, or `circled` when the cell's ring is darker than its middle (a donut). (b) A loop
  round the outside: the 4th lightest of 12 sectors of the band 1.13-1.42 radii (clear of the outline's blur and of the
  next bubble 6 mm on; a row label or a neighbour's mark darkens only a few sectors) set against the sheet's empties
  like the ring, bar 0.25 of the gap (`CIRCLED_OUT`); flagged `circled`. (c) `CIRCLED` 0.25 → 0.2. The bars, from
  per-bubble features of every read frame of both corpora: real marks' p25/p90 reach down to 0.52 (full page) and
  0.37 (half kit; hand-shaded s01 and s07: 0.1% under 0.44), so a bar that catches most crosses costs hand-shaded
  sheets dearly: p25/p90 < 0.5 or sector < 0.3 adds a flag to 0% of full-page and 1.55% of hand-shaded half-kit
  questions; < 0.55 or < 0.35 to 0.06% and 4.07%; < 0.6 or < 0.4 to 0.92% and 10.94%. Empty bubbles' outside score
  reaches 0.226 (full) and 0.383 (half) of the gap, 99.99th percentile 0.19 and 0.22: at 0.25 no question gains a flag.
  The ring at 0.2 adds 27 (0.11%) and 41 (0.12%). After, same photos: crosses read as a sure mark 86 → 46 (all wide
  pen, 0.4-0.9 mm: at photo resolution as streaky as hand shading), ticks 28 → 0, outside loops read blank 112 → 11
  (radius under 2.55 mm, inside the outline's blur), hugging rings read blank 71 → 59 (on the printed outline itself,
  radius ≥ 2.05 mm: pencil over the printed black adds no darkness, and no darkness bar can see it); shaded marks 85
  read, none flagged. Corpora: full page read 52.33% both, flag 5.99% → 6.10%, 0 silent; half kit read 65.78% both,
  flag 14.67% → 14.95% (glare 16.44% → 16.80%), 0 silent; synthetic hard evals (seed [3, k], 120 photos), 0 silent, read
  unchanged, flag 100 A-D 6d 12.46% → 12.57%, 100 A-D 12d 13.76% → 13.84%, 90 A-E 4d 14.03% → 14.25%, 60 multi-select
  6d 5.48% → 5.72%. Still open, for the owner: a wide-pen X still reads as a
  mark (a stricter bar costs 4-11% of hand-shaded questions, above); an X over a shaded bubble reads as that mark;
  a ring drawn on the outline itself, or hugging it from outside, reads blank. Tests:
  `test_circled_or_unshaded_mark_is_never_a_sure_blank` (now also light hugging and outside rings, wide-pen X and
  tick, and X and tick must be flagged), `test_cross_tick_and_outside_circle_say_so`; phone parity photo
  `synth-2200-strokes` now also carries an X, a tick and an outside loop.
- **2026-12-07: the stricter X and tick bar (owner's decision).** The owner chose fewer wide-pen X marks read as
  shading over fewer flags on hand-shaded sheets: `STROKE` 0.5 → 0.55 and `TICK` 0.3 → 0.35 (scan.py, read.dart
  `strokeShare`, `tickShare`). It only turns a sure mark unsure, so it adds flags and cannot add a silent error or a
  blank. Before → after, same photos and seeds as the review above: wide-pen X read as a sure mark 46 → 34 of 136 read
  rows (flagged `stroke` 57 → 68, `circled` 0 → 1); ticks read as a mark 0 → 0 of 112; outside loops read blank 11 → 11
  of 112; hugging rings read blank 59 → 59 of 112 (no darkness bar can see these, above); shaded marks 85 read both,
  none flagged. Corpora: full page (900 frames) read 52.33% both, flag 6.10% → 6.12%, 0 silent; half kit (2,180
  frames) read 65.78% both, flag 14.95% → 15.25% (glare 16.80% → 16.87%), 0 silent; its hand-shaded sheets s01 and
  s07 (363 frames, 3,612 questions) read 47.38% both, flag 21.84% → 24.31%, 0 silent (the review's per-bubble
  estimate: +2.52 points, 1.55% → 4.07% of questions not already flagged). Synthetic hard evals (seed [3, k], 120
  photos), 0 silent, read unchanged, flag 100 A-D 6d 12.57% both, 100 A-D 12d 13.84% → 13.85%, 90 A-E 4d 14.25%
  both, 60 multi-select 6d 5.72% both. Test: `test_stroke_bar_is_the_stricter_one`, and the same cases in the app's
  `solid_marks_test.dart`. Known limits, still open: a wide-pen X dense enough to look like shading (34 of 136 rows
  above) still reads as a mark; an X over an already shaded bubble reads as that mark; a ring drawn exactly on the
  printed outline, or hugging it from outside, reads blank.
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

## 2026-12-08: a code grid's rows and columns are fitted on their own

One local shift for a whole 10-row Student ID grid left its outer cells up to 0.5 mm (p90) off their outlines on a
curled page; a sharp photo then showed the outline in the ring band and flagged the ID `circled`. With the curl off
those flags vanished. Each row and each column of a `digit_columns` grid is now searched again within 1 mm of the grid's
shift (under half the pitch, so a line cannot take the next digit's). No threshold changed.

Size eval (3,000 photos each), photos read % / questions flagged %, 0 silent errors: 1280x720 87.1/11.7 before,
87.1/11.7 after; 1920x1080 87.5/12.3, 87.4/11.7; 4096x3072 84.2/15.5, 84.1/13.3; 4000x3000 83.2/15.6, 83.1/13.1.
8160x6120 (200 photos) 79.5/16.2,
80.0/14.1. The 16:9 1080p number is not the same photo shape as the 4:3 sizes: at 1440x1080 the eval gives 84.6/12.3,
within 1 point of 4096x3072 on both. Real corpora: 0 silent, the same photos read, flags 6.12 to 5.95%
(full page, 900 frames), 15.25 to 15.24% (half, 2,180), 16.87 to 16.37% (glare).

Camera-live review fixes (a grid's columns are now searched on the row-fitted centres): 0 silent errors. Size eval at
`--n 250` (1,000 photos, so only roughly comparable with the 3,000 above), read % / flagged %: 1440x1080 84.6/12.6
(84.6/12.3 above), 4096x3072 84.0/13.8 (84.1/13.3); 720p not rerun. Real corpora: full page 52.33/5.95 (unchanged),
half 65.78/15.22 (15.24), glare 39.78/16.37 (unchanged).

## 2026-12-08: a cubic page field replaces the local shifts; the loop band is wider

24 photos of one sheet from a Realme RMX3393 (3072x4096): 7 read, most refusals "doesn't line up" on 2–5 mm curl.

**Page field** (`fit_page`) in place of the per-question shift (±3 mm), the code-grid row and column fit, the
"far shift" refusal and the far-shift re-read:

1. per block, each question's shift within half a pitch, unwrapped down the block; the whole-pitch offset (±1 in x and y)
   is the one at which the blank paper round the block matches the rendered blank sheet;
2. every bubble outline is searched ±1 mm round that; those > 0.6 mm from their question's median are left out;
3. one cubic per axis over the page (20 numbers), reweighted least squares; every bubble gets its own centre;
4. refuse when a block's whole-pitch margin is < 0.025 or more than 10 % of questions have a median residual > 0.6 mm
   (the fill sample is 1.35 mm in radius); flag `ambiguous` any single question over 0.6 mm.

The prototype wrote the margin cut as 0.03 but rounded to 2 decimals first; 0.025 is what its numbers were measured
with. A model is what makes the residual a check: with every question fitting itself, 12 silent errors on the 24.
A thin-plate spline read no more and can bend to a wrong match; a plane per block is too stiff (9 of 24); ECC flagged
far more. `white_sheet` still looks at the printed places: sampled on the fitted outlines, a curled ×2 overexposed photo
passes for a clean scan and 6 answered questions read as sure blanks. A pure white curled render is refused for the
same reason.

**Loop band** `OUTSIDE` 1.13–1.42 → 1.13–1.7 radii: a pencil loop hugging a bubble at 2.6–3.9 mm read as a sure blank.
On the 24 photos it is flagged in 11 of 14 reads (was 7); 3 loops too faint for any darkness bar remain silent (known gap).
On 363 corpus frames the wider band added no flag.

**Preview check** (`preview_gate`): the same alignment steps at 4 px/mm on a 1200x1600 frame. It fails the photos
refused for squares or alignment and cannot see pencil shine or glare.

**Gate** (with the 4th-square locate, ADR-0001), 0 silent errors everywhere. Real corpora, read % before → after: full
page (900) 52.3 → 61.9 (flags 5.95 → 5.83 %), half (2,180) 65.8 → 69.2 (15.2 → 15.3 %), half glare (362) 39.8 → 43.7;
all 184 uncut refused. Missed flags per read photo did not rise (0.33 → 0.30 full, 0.36 → 0.35 half). Size eval, 4:3,
3,000 photos: 3072x4096 94.6 % read / 12.3 % flagged, 1080x1440 94.9 / 12.2 (nearest earlier figures: 4096x3072
84.1 / 13.3, 1440x1080 84.6 / 12.3). Synthetic 3–5 mm curl (1,000): 93.9 % read (12.5 % before). The 24 real photos:
7 → 14 read.

## 2026-12-09: pencil sheen: thresholds per block, and a shining middle is not a stroke

The owner's "Mark test" sheet on a bed under a room lamp (6 Realme photos) was refused "most marks unclear": graphite
shines, so the answers scored 0.11–0.26 (empties ≤ 0.058) while the ID, shaded harder, scored 0.53–0.6 and set the
sheet's one split. Every answer fell in the unsure band. On the photos that read, the ID often flagged `circled`
("No student ID"): a fill heavier at the rim, its middle lighter from light off the graphite, failed `STROKE`
(p25 < 0.55 p90) and the lines path named it circled.

1. **`block_thresholds`**: each printed block (`_blocks` of the printed sheet, not the fitted one, whose centres split
   it) splits its own scores with the sheet's rule (Otsu; ghost/low/high at 0.15/0.35/0.65 of the gap) but without
   the absolute floors. It uses them only if they are lower than the sheet's (`high`), the block is mostly answered
   (marks in ≥ 0.5 of its rows, `BLOCK_SHARE`), the gap is ≥ 0.08 (`BLOCK_GAP`) and ≥ 10× the empties' MAD spread
   (`BLOCK_SIGMAS`). On the 24 photos the gap is 0.144–0.153 on sheen blocks, ≥ 0.23 elsewhere, and gap/σ ≥ 15 on every
   block (20–28 on sheen). A mostly blank block keeps the sheet's thresholds. `solid_marks` and `circled` run per set of
   questions sharing thresholds, so a block's empties set its own circle bars.
2. **Shining middle**: the `STROKE` clause skips a cell whose middle disc (`MIDDLE`, 0.25 of the radius) is lighter
   than its inside's mean yet ≥ 0.5 × `low` (`MIDDLE_INK`): an X is darkest where it crosses. The `low` quarter and
   `TICK` clauses are untouched. **Owner's call, 2026-12-09:** a shaded bubble with a light but inked middle (synthetic
   donut, hole ≤ ~1 mm) reads as its mark (36 → 63 of 152 in the id-circled prototype); a paper-white middle (under the
   0.5 ink floor) stays flagged.

The "most marks unclear" refusal stays as the last guard. Numbers, before → after (0 silent errors besides the noted):

| set | before | after |
|---|---|---|
| 24 Realme photos (gates on) | 14 read, 95 flags, ID read 10 of 14 | **20 read** (all 6 sheen), 144 flags, **ID 20 of 20**; silent: the faint q11 loop, 3 → 1 |
| synthetic sheen (size_eval sets, 1080x1440 4:3, answer ink × 0.35–0.65, ID dark; 200) | 67 % read, 66 refused, 2 silent | **94.5 %** read, 11 refused, 1 silent (both engines: below) |
| corpus subset, every 10th frame (363) | full 56.7 % / half 72.5 % / glare 43.2 %, 0 silent | 56.7 / **78.4** / 43.2 %, 0 silent |
| size_eval 1080 4:3, n 50 | 96 % / 12.79 % flagged | 96 % / 12.75 % |

Sheen photos read with 8–11 of 21 questions flagged: marks with a one-sided glint still fail `TICK` or the stroke test
and are flagged, never read wrong. The half-sheet subset's missed flags rose 57 → 67: planted faint marks (0.19–0.26)
that now read as the right answer, as the block's own bar has no 0.25 floor. Kit sheet 11 f002's very faint q15 is now
flagged `ambiguous` (the mark seen) instead of `faded`. Open: the synthetic silent error is a planted *faint* mark further
lightened by sheen (0.133) in a block whose other half is unlit, so its dark marks set a ghost bar of 0.147; the old
engine misses it the same way. Separately, a thin pen X on a small True/False bubble in a 960x1280 photo (fixture
seed 2500) reads as a sure mark in both engines, sheen or not (quarter 0.62 of the ink, sectors 0.60): not this change.
