# ADR-0009: Two (later four) answer sheets per A4 page

**Status:** Accepted for 2 per page (owner, 2026-12-06); 4 per page stays future · **Date:** 2026-11-26, accepted 2026-12-06

## Context

Paper costs money in Philippine schools, and a 20-item quiz on a full A4 sheet wastes half the page. Teachers
should be able to print two answer sheets per A4 page, cut the page in half, and scan each half exactly like a
full sheet, with the same accuracy (0 silent errors, ADR-0005, ADR-0007). Four per page for 10-item checks comes
after. Design: `docs/superpowers/specs/2026-11-26-half-page-sheets-design.md`.

## Decision

- **Template format 2** = format 1 plus a required `"print": {"paper": "a4", "per_page": 2|4}` and an optional
  `"bubble": {..., "letters": true|false}` (default false). How a sheet is printed and whether its bubbles carry
  letters change what the teacher and the camera see, so they get a new format number rather than keys an old app
  would ignore. Both engines accept formats 1 and 2 only.
- In format 2, `page` is **the cut sheet** (210 × 148.5 mm for 2 per page, 105 × 148.5 for 4), and template space,
  alignment and every bubble are relative to it, so the engine reads a half exactly like a page.
- Layout writes format 2 only when the quiz spec asks for `per_page` 2 or 4. No `per_page`, or `per_page: 1`, gives
  today's format-1 template byte for byte; old quizzes keep their stored template.
- Each cut sheet keeps four 12 mm ArUco markers at 8 mm from its edges, carrying the quiz number (ADR-0001), and the
  calibrated bubble size, pitches and engine constants. Half page: ID block at x 30, y 56; question columns beside
  it, starting at the ID block's right edge + 8 mm, first row y 67, last row centre ≤ 122.25 mm.
- Multi-up is **A4 only** in this phase (owner, 2026-11-26).
- A photo showing two copies' markers is refused as `UncutSheet` ("Cut the sheet in half first"); one copy alone in
  view is read. A **marker-fit check** maps all 16 marker corners through the fitted homography and refuses when any
  lands more than 2.0 mm from its template position, catching four markers taken from different copies. It was for
  format-2 templates only; since 2026-12-06 it runs on every format (see "Review" below).
- Letters inside bubbles are a constant (`LETTERS_IN_BUBBLES`, starting false) decided by an A/B test, synthetic
  then on paper, with the rule fixed in the spec; they apply to multi-up sheets only.
- The New quiz control ("Sheets per A4 page") stayed behind a compile-time flag until 2 per page passed its paper
  gate; since 2026-12-06 it shows in every build, offering 1 or 2 per page (1 stays the default). 4 per page stays
  hidden until its own gate.

## Consequences

- Full-page quizzes, old and new, read, lay out and print exactly as before.
- An older app restored from a backup holding format-2 quizzes cannot parse their templates; it leaves them out
  rather than reading them wrongly.
- Two new refusals exist for format-2 templates only, so multi-up sheets can be refused more often than full pages.
- A same-quiz fold-over (ADR-0001 limit 1) is as possible with halves as with full sheets; the marker-fit check does
  not claim to catch it.
- Acceptance needs a paper gate per format (ADR-0007); the numbers go here when it passes.

## Paper gate, 2 per page (Task 10, 2026-12-05)

The half-page kit (`corpus/half/KIT.md`) filmed on a Realme phone: 2,180 frames (`bubblelibre eval` on
`corpus/half/frames`, templates `template.json` and `template-full.json`). Sheets 11 and 12 are a photocopy.

| | before the photocopy fix | `marker_ink` < 0.6 | < 0.65, shipped (ADR-0005, 2026-12-05) |
|---|---|---|---|
| silent errors, half sheets | **7** (all sheet 11 q15: a planted very faint mark on the photocopy, read blank) | **0** | **0** |
| read rate | 62.11% | 62.11% | 62.11% |
| flag rate | 12.81% | 13.72% | 14.55% |
| glare group (362 frames) | 0 silent, read 38.67%, flag 13.91% | 0 silent, read 38.67%, flag 15.07% | 0 silent, read 38.67%, flag 15.88% |
| uncut pages (184 frames) | 184/184 refused, 0 read | unchanged | unchanged |
| marker-fit refusals of otherwise readable frames | 4.58% (bound: 2%) | unchanged | unchanged |
| full-page corpus (900 frames) | 0 silent, read 51.78%, flag 5.19% | unchanged | 0 silent, read 51.78%, flag 5.54% |

The check flags every blank answer as `faded` when the printed black is light. That is not only the photocopy: 38%
of read frames of ordinary printed half sheets measure under 0.65 (median 0.68, p5 0.55), nearly all in dim window
light, where most window frames get the flags. The owner accepted that cost for the margin over the copy's 0.39-0.52.

The marker-fit share is over its 2% bound; that check is a separate item. Status stays Proposed and the
"Sheets per A4 page" flag stays off until the owner decides.

### In-app stack (pass item 5, 2026-12-06)

The owner printed the quiz "Half test" (20 items, A to D, 6-digit IDs, 2 per page) from the app on an Epson L5290,
cut 12 halves, shaded them by hand for the 12 made-up students 100001 to 100012 (with faint, double and erased
marks), and scanned them in the app on the Realme with auto-capture.
- **Every half was saved to the right student.** 8 IDs read at once. 4 IDs were flagged `ambiguous`, and the teacher
  picked the student, so none was saved to the wrong one.
- **Every unsure answer was flagged,** never guessed: 21 flags in all (double, erased, faint, ambiguous, and one
  `faded`).
- **Two halves were scanned twice.** The repeat was saved as a sheet with no student, shown under "Sheets with no
  student", and the owner removed it.
- **After the check, all 240 answers matched the owner's written answers.** That is 0 silent errors.

Item 5 passes. The marker-fit share (item 6, 4.58% against 2%) was still open, and status stayed Proposed until the
owner decided on the flag.

### Decision (owner, 2026-12-06)

The owner turned on 2 per page for everyone and asked for the marker-fit refusals to be fixed alongside. The
compile-time flag is gone: "Sheets per A4 page" shows in every build. 4 per page stays future, behind its own gate.

### Marker-fit refusals fixed (item 6, 2026-12-06)

**Cause:** the fit, not the bound. Both engines fitted the photo-to-sheet homography with RANSAC at a 4 px
(0.5 mm) inlier bound. In a small video frame a 12 mm marker spans 14 to 35 px, so its corners carry about
0.5 mm of noise. RANSAC then kept three markers, threw the fourth out as an outlier, and extrapolated it: the
refused frames missed by 2.1 to 13.3 mm, always at one marker, while a least-squares fit of the same corners missed
by at most 1.5 mm. 94 of 1,654 half-sheet frames with four markers were over 2 mm (53 lamp, 22 window, 19 shadow;
every sheet; 54 of the 542 frames at 720×400 and 40 of the 1,112 at 1280×720). Paper curl, a crooked cut and lens
distortion stay well inside the bound: a least-squares fit of all frames gives median 0.64 mm, p99 1.46 mm.

**Fix:** both engines fit the homography by least squares over all 16 marker corners (`findHomography`, method 0)
instead of RANSAC, for every format. The bound stays 2.0 mm. Tests: a low-resolution copy (1.3 px/mm, 0.4 px corner
noise) fits under 2 mm in Python and Dart (RANSAC: 3.1 and 4.2 mm).

| `bubblelibre eval` | before (RANSAC) | after (least squares) |
|---|---|---|
| marker-fit refusals of otherwise readable half frames | 4.58% (bound: 2%) | **0%** (max fit 1.78 mm, p99 1.46) |
| half sheets (2,180 frames): silent errors, read, flag | 0, 62.11%, 14.55% | **0**, 65.78%, 14.54% |
| glare group (362 frames) | 0 silent, read 38.67%, flag 15.88% | 0 silent, read 39.78%, flag 15.77% |
| uncut pages (184 frames) | 184/184 refused, 0 read | 184/184 refused, 0 read |
| full-page corpus (900 frames) | 0 silent, read 51.78%, flag 5.54% | 0 silent, read 52.33%, flag 5.52% |

The cost: a mix of copies' markers now misses by at least 3.4 mm, not 6. A homography can stretch to two copies'
corners, so only the shape of each 12 mm square shows the mix, and least squares spreads that over all 16 corners
(RANSAC put it all on one marker). Every constructed mix, 2 and 4 per page, flat, tilted and at 1.1 to 2.6 px/mm
with 0.4 px noise, still misses by 3.46 mm or more, against a real-frame maximum of 1.84 mm: the margin over the
bound is 1.7×, no longer 3×. The tests now hold mixes above 1.5× the bound.

### Review (2026-12-06): the marker-fit check runs on every format

Least squares has no outlier rejection, and full pages had no marker-fit check, so one bad marker corner (glare, a
partly hidden marker) now pulled the whole page. With one corner moved on real full-page frames (159 readable frames
each), 10 mm read 2 silent errors (s01-myphone-shadow f036, f039); RANSAC had thrown such a corner out. The check
now runs on every format, in both engines, at the same 2.0 mm. Real full-page frames fit by least squares stay well
under it (900-frame corpus: median 0.59, p99 1.10, max 1.49 mm; full-page glare frames max 1.57 mm), so no full-page
photo is newly refused: the full corpus still reads 52.33% with 0 silent errors.

| one marker corner moved, after the change | 2 mm | 5 mm | 10 mm | 20 mm |
|---|---|---|---|---|
| full page (159 frames): refused / silent errors | 5 / 0 | 159 / 0 | 159 / 0 | 159 / 0 |
| half sheet (234 frames): refused / silent errors | 8 / 0 | 234 / 0 | 234 / 0 | 234 / 0 |

A whole marker moved 3 to 8 mm is a shape a homography can take as perspective, so the check does not see it; the
local outline search and the "doesn't line up" refusal do: 0 silent errors at every step, on both kits. A missing
marker is always refused (3 of 4 found).

**The 2.0 mm bound stays.** Tightening it to 1.8 mm would sit 0.02 mm over the largest real half-sheet frame (1.78
mm) and start refusing good photos, for margin that the other checks already give: every real mix (896 mixes built
from the 128 uncut frames with one marker per id, scanned with the marker-fit bound switched off) was refused by
"doesn't line up" (617) or "too unclear" (279), none read. The marker-fit check is the first of two guards against
a mix, not the only one.

## Addendum, 2026-12-06: full pages use the beside geometry as a fallback

A full-page quiz that does not fit below the Student ID block is laid out again with columns beside it, using the
half page's column start (ID right edge + 8 mm), first row and note band (spec `2026-12-06-sheet-100`). Quizzes that
fit today keep their exact template (400 random specs pinned in `engine/tests/data/classic_layouts.json`). The sheet
stays format 1 (it only stores block positions), the reader is unchanged, and there is no new ADR: no new format and
no new reading rule. A to D reaches 100 on A4 at every ID width. The owner waived the print-and-scan gate on the
synthetic evidence; the first real 100-item sheets are watched in tester feedback.
