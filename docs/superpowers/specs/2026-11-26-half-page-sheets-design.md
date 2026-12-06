# Half-page sheets (Phase C): design

**Status:** waiting for the owner's approval
**Replaces:** Phase C of `docs/superpowers/plans/2026-11-04-app-design-v3.md` (Tasks 6 and 7), which is out of date.
**Boards:** `AnswerSheet.dc.html` (2 per A4), `AnswerSheetQuarter.dc.html` (4 per A4), `NewQuizOpen.dc.html`
("Sheets per A4 page") on the live canvas. Audit items: AE1, AE2, AE3, E1, D1, D6, D8 in
`docs/superpowers/specs/2026-11-07-canvas-audit/ui-audit-print.md`.
**Binding:** ADR-0001 (markers carry the quiz number, all 4 required), ADR-0004, ADR-0005 (0 silent errors, flag
rather than guess), ADR-0006 (offline), ADR-0007 (real-paper corpus gates accuracy).

Calls I made without the owner's explicit say are marked **(my call)** and listed again at the end.

## Intent

Paper costs money in Philippine schools. A 20-item quiz on a full A4 sheet wastes half the page. Teachers
should be able to print two answer sheets per A4 page, cut them in half, and scan each half exactly like a full
sheet today, with the same accuracy. Four per page for 10-item quick checks comes after that.

## Goals

1. **2 per A4** (cut in half) for new quizzes, read with 0 silent errors on real paper.
2. A photo of an **uncut page** is never read wrongly: it is refused with "Cut the sheet in half first".
3. **Letters and digits inside the bubbles** are decided by an A/B test on paper, not by taste.
4. **4 per A4** (cut in 4, up to 10 items), after 2 per A4 has passed its gate.
5. New quiz gets **"Sheets per A4 page"**: 1, 2 or 4, with the options that don't fit disabled and the reason shown.

## Non-goals

- No change to full-page sheets. A new full-page quiz is laid out exactly as today (format 1, same bytes).
- No bigger bubbles. The board draws 6.1 mm answer bubbles; we keep 4.5 mm (see "Geometry") **(my call)**.
- No new marker system and no QR code. Markers stay ArUco `DICT_5X5_1000` carrying the quiz number (ADR-0001).
- No Letter-paper multi-up. 2 and 4 per page are A4 only in this phase **(my call; owner question 1)**.
- No change to how quiz numbers are chosen: they stay random and are never reused (ADR-0001 note of 2026-11-06).
- No stack re-arm work for the capture gate (ADR-0005 note of 2026-11-04 stays open).

## Anti-goals (a failure even if it works)

- Any wrong score not flagged (a silent error), on any format, in any frame of the paper gate.
- An uncut page read as if it were one sheet, with answers from a mix of the two copies.
- An old quiz reading differently after the update, or its reprint changing.
- The phone reading a photo that the Python engine refuses (parity rule: the phone may flag or refuse more, never less).
- A teacher's choice changed without telling them (for example "2 per page" quietly becoming "1 per page").
- Any network use.

## Decisions (the owner's order)

1. **Two per A4 first.** Each half is its own sheet with its own four markers. A photo with two copies of the same
   markers is refused with "Cut the sheet in half first". Reading the top half of an uncut page is not attempted:
   refusing is provably safe and costs one cut, while "safe to read the top half" would need its own paper proof
   **(my call: refuse; see "Uncut photos" for the one case that still reads, and why it is safe)**.
2. **Letters and digits inside the bubbles** are A/B tested, synthetic first, then on paper, both versions in the
   same gate. The decision rule is fixed below before any numbers come in.
3. **Four per A4 (up to 10 items)** after 2 per A4 passes. Same template format and code paths, its own paper gate.
4. **"Sheets per A4 page"** on New quiz and Edit quiz, options that don't fit disabled.

## Template format and versioning

Today every template is `"format": 1`, and the format already stores the page size, bubble size, pitches and
marker size. A half page is mostly a smaller page. What format 1 cannot say is how the sheet is printed
(copies per A4) and whether the bubbles carry letters. Those two change what the teacher sees and, for letters,
what the camera sees, so they get a new format number rather than optional keys an old app would ignore.

- **Format 2** = format 1 plus:
  - `"print": {"paper": "a4", "per_page": 2}` (required in format 2; `per_page` is 2 or 4).
  - `"bubble": {..., "letters": true|false}` (optional, default false). Letter size and grey are constants of
    format 2. Changing them later means format 3, so a reprint always matches what was printed.
- `page` in a format-2 template is **the cut sheet**: 210 × 148.5 mm for 2 per page, 105 × 148.5 mm for 4.
  Template space, alignment and every bubble position are relative to the cut sheet, so the engine reads a half
  exactly like a page.
- **Layout writes format 2 only when the quiz spec asks for `per_page` 2 or 4.** A spec with no `per_page` or
  `per_page: 1` gives exactly today's format-1 template, byte for byte. Old quizzes keep their stored template
  (`templateJson`) and are never re-laid out, so they keep reading exactly as now.
- The quiz spec gains `"per_page": 1 | 2 | 4` (default 1). `letters` is not a teacher choice: layout uses the
  constant `LETTERS_IN_BUBBLES`, set once by the A/B result (it starts `false`). The kit may override it in a spec
  to print both variants.
- Python `from_dict` and Dart `Template.fromJson` accept formats 1 and 2 and refuse anything else, as today.
  The `Template` object gains `per_page` (1 for format 1) and `letters`.
- **Older app builds:** a backup with format-2 quizzes restored into an app from before this change cannot parse
  those templates. `allTemplates` already leaves an unreadable template out, so those quizzes cannot be scanned
  there, and nothing is read wrongly. Restores normally go forward; noted as a risk, not fixed.

## Geometry of a half page (2 per A4)

Calibrated values stay: bubble 4.5 mm, pitch 6.5 mm across and 6.0 mm down, `SEARCH_MM` 3, `FAR_SHIFT_MM` 2, the
ring kernel, the 60% inner disc. Every engine constant was tuned on these, so the paper gate tests one new thing
(the cut page) rather than three **(my call)**. The board's 6.1 mm bubbles are a later, separate change if wanted.

All in mm, in the cut sheet's own space (0,0 at its top-left), page 210 × 148.5:

| Element | Where |
|---|---|
| Markers | 12 mm ArUco, 8 mm from each edge of the cut sheet, as today (see "Markers") |
| Header (mark, meta line, quiz name, class, rule) | Same as the full page: y 8.9 to 22, x 22 to 188 |
| Name field | x 20, y 26, w 170, h 10 (same as the full page) |
| Student ID block | x 30, first row y 56 (same as the full page), 10 rows to y 110 |
| Panel (teacher note, then the MARK legend) | x from max(86, last ID bubble centre + 8) to 188, y 37 to 51 |
| Question area | columns start at the ID block's right edge + 8; titles at y 55; first row y 67; last row centre ≤ 122.25 (10 rows per column) |
| Footer "BubbleLibre template N" | as the full page, bottom centre between the markers |

The house rule holds: new ink stays at least 7 mm from any bubble centre (panel bottom 51 vs first rows at 56 and
67, horizontally clear of the ID column). The first-row y and the column start are layout constants of the
`per_page: 2` geometry, not of the format: format 2 only records the result, like format 1.

## Markers

Keep **12 mm ArUco markers, 8 mm margin**, on every cut sheet **(my call)**. Reasons:

- D1: the board's 4.8 mm plain squares cannot carry the quiz number. A 4.8 mm ArUco marker has 0.7 mm cells; the
  capture gate looks at a 360 × 640 preview, where a half page is about 3 px per mm, so about 2 px per cell: too
  small to decode reliably.
- A half page fills the camera's frame with the phone closer than a full page, so a 12 mm marker is larger in the
  photo than it is today. Nothing gets harder for the detector.
- The corners are dead space anyway: bubbles must keep out of the marker corners, and the capacity targets below are
  met with 12 mm markers.
- **Cut tolerance:** the marker on the cut side sits 8 mm from the cut line. A cut up to 5 mm off the line leaves the
  marker whole with at least 3 mm of white around it (ArUco needs about one cell, 1.7 mm, of quiet zone). The paper
  gate includes cuts 4 mm off the line and one sheet torn along a fold.

Smaller markers stay possible later; they are not needed for capacity and would add a variable to the gate.

## Student ID width per format (D6)

Student ID digits belong to the quiz (4 to 12, default 6) and usually come from the class list, so the digit
stepper is **never** limited by the format. Instead, a format the digits don't fit is disabled, with the reason.

| Format | Max ID digits | What the UI does above it |
|---|---|---|
| 1 per page | 12 | (always fits) |
| 2 per page | 12, with fewer questions as digits grow (table below) | never disabled for digits alone |
| 4 per page | 7 for T/F and A to C, 6 for A to D, 5 for A to E | 4 is disabled: "4 per page holds IDs up to 6 digits" (the number for the quiz's choices) |

The board's 4-per-page sheet draws 8 digits beside A to D. That needs smaller ID bubbles than 4.5 mm; we keep 4.5 mm,
so the quarter sheet holds 6 **(my call)**.

## Capacity per format

Capacity is **whatever `layout_sheet` fits**, so there is one source of truth: the UI asks layout, never a table.
For orientation, one section of one answer type, measured with a prototype of the geometry above (the real layout
must reproduce these; a test pins them):

**1 per page (today, unchanged):** T/F 120+, A to C 110, A to D 88, A to E 66, at any ID width. (The board's "1 per
page fits up to 60" is sample text.)

**2 per page:**

| ID digits | T/F | A to C | A to D | A to E |
|---|---|---|---|---|
| 4 | 50 | 40 | 30 | 30 |
| 6 (default) | 40 | 30 | 30 | 20 |
| 8 | 40 | 30 | 20 | 20 |
| 10 | 30 | 30 | 20 | 20 |
| 12 | 30 | 20 | 20 | 10 |

This matches the board's "2 up to 20" (A to D, 8 digits) and does better at 6 digits.

**4 per page** (105 × 148.5): one answer column of up to 11 rows beside the ID block. The owner's limit is **10 items**,
so 4 per page is offered for 1 to 10 items when the ID fits (table above). Quarter geometry: ID block x 19, first row
y 57, question titles at y 45, name field y 22 h 8, panel y 31 to 40 above the ID block, right edge of bubbles ≤ 97.
Provisional until its own build (Task 11 of the plan); the 10-item limit and the digit limits are the contract.

Mixed sections (T/F plus A to D) are fitted the same way: layout tries them, the option is disabled if they don't fit.

## Uncut photos

### What the camera can see on an uncut page

Every copy on the page carries the same quiz number, so the same four marker ids repeat once per copy.

1. **Two (or four) copies in view:** some marker id appears twice. Python and Dart already refuse a photo where the
   same marker appears twice (`identify_template`, added for stacked sheets). New: when the ids decode to a quiz
   on this phone whose template has `per_page` > 1, the refusal is a distinct error, `UncutSheet`, and the scanner
   shows **"Cut the sheet in half first"** with the line "Show one sheet at a time" (4 per page: "Cut the page into 4
   first"). Otherwise the old "markers disagree" refusal is unchanged.
2. **Exactly one copy's four markers in view** (the other copy is out of the frame or folded under): this is read.
   It is safe because alignment uses only that copy's own four markers, every bubble sampled lies inside them, and
   the image the engine sees is the same as a cut half's. Nothing from the other copy can enter the reading.
3. **Four markers from different copies, one of each corner, with the others missed** (for example the middle
   markers lost to glare or a fold, leaving the page's outer four corners): no id repeats, so the duplicate check
   passes and the ids decode to the right quiz. The marker-fit check below refuses it as `MarkerFit`, with the
   can't-read wording ("retake with all four corner squares in view"), not "Cut first": without a repeated marker
   the engine can't tell this from a cut half with one badly detected marker (coordinator's call, 2026-11-26). Today nothing would stop this: alignment would squash the A4 page
   onto the half-page template, the outline-based checks would see no outlines anywhere (so no relative low contrast),
   and blank readings could come out unflagged (reasoned from the code, not measured). **This is the case a new check must catch.**

### The marker-fit check (new, format 2 only)

Alignment fits one homography to the 16 corners of the four markers (`findHomography`, RANSAC, as today). New: map
all 16 detected corners through it into template space and measure how far each lands from where the template
puts it. If the largest distance is over **2.0 mm**, refuse as `MarkerFit` (format 2 only), counted apart from
`UncutSheet`.

**Why it is reliable:** a real cut sheet is one flat plane, so one homography maps all 16 corners almost exactly,
whatever the tilt. Copies on a page are offset by a whole copy's width or height, so four markers from two or more
copies sit where no flat sheet of the template could put them *given their own size and shape*: the page's outer
corners are twice as far apart as the markers' size allows, and a sideways mix is sheared while the markers are not.
RANSAC may fit three of the markers and drop the fourth, but the check measures all 16 corners, so the dropped marker
still shows. Measured on synthetic marker corners (flat and strongly tilted, 0.05 mm of corner noise, every
combination of copies for 2 and 4 per page): one copy 0.12 mm at most, any mix **6.35 mm at least**. The 2.0 mm bound
sits more than 3× from both.

**Measured in Task 3 (why the first draft's 0.7 mm bound on read frames was dropped).** Synthetic: one cut half at
`hard` realism (40 seeds) median 0.38, max 0.72 mm; one copy of a curled uncut page in view, up to 1.2 mm; photos of
all 14 two-per-page mixes at least 6.42 mm, 40 sampled four-per-page mixes at least 6.99 mm. Real paper, the full-page
corpus (format 1, measured only, 900 frames, 466 read): median 0.88, p95 1.54, p99 4.65, max 12.24 mm; 332 read
frames are over 0.7 mm, 6 (1.3%) over 2.0. The large ones are tilted 720p frames with 25 to 45 px markers, where RANSAC
fits three markers and the fourth lands 4 to 12 mm off. So 0.7 mm is not reachable on real paper; 2.0 mm stays,
because every mix measured is over 6 mm (refusing more is safe) and it costs about 1% of readable frames. The real
spread overlaps the mix range at the extreme, which is why the refusal says "retake", not "cut".

A simpler ratio check (marker spacing against marker size) was worked through and rejected: it misses a sheared mix
on 4 per page (two copies' tops and bottoms side by side), where every side changes by less than 1.4×.

The check runs only for format-2 templates, so old quizzes and full-page quizzes read exactly as now.

## Letters and digits inside bubbles: the A/B test

**Why it is a risk (E1, D8):** fill scores average the inner 60% of each bubble (a disc 2.7 mm across), exactly where a
printed letter sits. A letter raises every empty bubble's score, unevenly ("B" is darker than "I"), which narrows the
gap between empty and marked and can push empty bubbles into the ghost band.

**Variants:** A = no letters (column letters above the columns, digit labels left of the ID rows: today's look).
B = letters in the answer bubbles and digits in the ID bubbles, grey, about 2.0 mm cap height, centred, column headers
dropped. Layout and bubble positions are identical in A and B, so the only difference is the letters.

**Step 1, synthetic (cheap, before paper):** render the same half-page quiz as A and as B at two greys (darkness
0.35 and 0.55), 300 `--realism hard` photos each with the same fill plans. Report per variant: silent errors, flag
rate, read rate, and the spread of empty-bubble fill scores. A grey with any synthetic silent error is dropped. The
darkest surviving grey goes to paper as B (darker letters are easier to read for students). If none survives, B is
dropped, A ships, and the owner is told with the numbers.

**Step 2, paper:** A and B are both in the paper gate (same fill plans, same lights, same phone).

**Decision rule (fixed now):** B ships only if, on paper, B has **0 silent errors**, its flag rate is at most **2
percentage points** above A's, and its read rate at most **5 points** below A's. Otherwise A ships, which is D8's
fallback and needs no redesign. **(my call: the 2 and 5 point margins)**

## Capture gate changes

- A preview frame in which any marker id appears twice never counts as steady and never fires. Its hint is "Cut the
  sheet in half first". This saves a refused photo and the retake loop. (Firing less is allowed by the parity rule.)
- No other change. The gate's thresholds (3 steady frames 0.5 s apart, 1.5% movement, sharpness 150, re-arm after
  5 frames with no marker) were calibrated on full-page videos. The paper gate replays the half-page videos through
  the gate and must show it never fires on a frame the reference reads wrongly; if the fire rate is poor, the
  thresholds are re-tuned in a follow-up with the same corpus, not in this phase.
- `misaligned` (10% of questions shifted 2 mm or more) has fewer questions to average on small sheets: on a
  10-item quarter sheet, 2 shifted questions refuse the photo. That leans toward retakes, which is allowed.

## Print: page, header, legend, cut line

- The PDF page is A4. The template's cut sheet is drawn `per_page` times: 2 per page at y 0 and 148.5; 4 per page at
  (0, 0), (105, 0), (0, 148.5), (105, 148.5). Every copy is identical.
- **Cut line:** a dashed 0.4 mm grey (#5A5F65) line along each cut, with a scissors icon and "Cut here" centred on it
  (board). It lies 8 mm from the nearest marker edge and 26.25 mm or more from the nearest bubble centre (marker edge at 140.5 and last bubble centre at 122.25, against a cut at 148.5). A test
  renders the page and asserts the detector finds exactly 4 markers per copy, never a false one from the scissors.
- **Header** on the half page: the same header the full page has today (mark, meta line "20 items · A–D · date",
  quiz name scaled to fit, class with colour square or a write-on line for several classes, rule at y 22), at the
  same coordinates. The quarter page has room only for the meta line and the quiz name between the top markers
  (x 22 to 83); the class line moves to the name field's right end **(my call)**.
- **Panel** on the half page (x from max(86, last ID centre + 8) to 188, y 37 to 51): the teacher's note on
  top (since 2026-12-06 with no caption, just the bar and the note: ux-batch spec, "Owner's phone test"), shrunk to fit at no less than 2.0 mm cap height, then the MARK legend in one row ("Dark pencil · one per row",
  or "Dark pencil" alone with multi-select). If the note cannot fit at 2.0 mm, the New quiz counter shows the lower
  limit for that format (for example "90 / 90") and the text is never cut off in print. The quarter page gets the
  same panel at y 31 to 40, so its note limit is lower again (the builder measures and the counter follows).
- **Letters:** only if B wins the A/B (see above).
- **Screen preview** (`sheet_preview.dart`) shows one cut sheet, as the student will see it.

## New quiz: "Sheets per A4 page"

- In More options, as on the board: 1 "full page", 2 "cut in half", 4 "cut in 4". The default is **1** until 2 per page
  passes its gate; after that the default becomes 2 when the quiz fits **(my call; owner question 2)**.
- An option that doesn't fit is disabled and the line under it says why, computed from layout for the current
  questions, choices and digits, for example "1 per page fits up to 88, 2 up to 30, 4 up to 10. This quiz has 34, so 2
  and 4 per page are off." For digits: "4 per page holds IDs up to 6 digits."
- If a later change (more questions, more digits) makes the chosen option not fit, the choice moves to the largest
  number that fits and the line says so in the same place: "Changed to 1 per page: 34 questions don't fit 2 per page."
  It is never changed without that line.
- On A4 only; on Letter, 2 and 4 are disabled with "Only on A4 paper".
- Edit quiz shows the same control, locked once the quiz is printed or scanned, like the layout and digits today.
- 4 per page is **not shown** until it has passed its own gate; until then the control has 1 and 2 **(my call)**.
- Until 2 per page passes the paper gate, the control is hidden behind a compile-time flag in the app
  (`multiUpSheets = false`); the engine work ships dark.

## Scanner

A new problem card, **"Cut the sheet in half first"** (4 per page: "Cut the page into 4 first"), with "Show one sheet
at a time", shown for `UncutSheet`. It behaves like "Can't read this sheet": nothing is saved, it doesn't pause
scanning, and it signals once per sheet.

## The paper gate (owner's procedure)

ADR-0007 applies: the bar is **0 silent errors**. Run once for 2 per page (with the A/B), later once more for 4 per page.

**What gets printed** (the builder generates it with `bubblelibre kit --per-page 2 ...`, plan Task 9):

- 12 half sheets of one 20-item A to D quiz with 6-digit IDs: 6 in variant A, 6 in variant B. In each variant, 1 is
  shaded by hand (pencil, with the faint, double and erased marks the kit asks for), 4 come pre-filled from
  `filled.pdf`, 1 is a photocopy of a pre-filled one. Every 4th is pen, as today.
- 3 **uncut** pages: top copy filled, bottom copy left blank.
- Of the 12 halves, cut 1 about 4 mm above the line, 1 about 4 mm below, and **tear** 1 along a fold instead of cutting.
- Print at 100% ("Actual size"), plain A4, on the printer teachers use. Print one extra page with "Fit to page" and
  include its two halves as extra sheets.

**How to film** (as the first corpus): for each half sheet, three 30-second videos on the teacher's phone: lamp,
window light, shadow. Move slowly, tilt, go near and far, flash on once, keep all four corner squares in view. Name
them `sNN-<phone>-<light>.mp4`. For each uncut page, one 30-second video: 10 s with the whole page in view, 10 s close on
the top half only, 10 s on the bottom half only; name them `uNN-<phone>-lamp.mp4`. Then, in the app with auto-capture,
scan the 12 halves as a stack once and write down what each card said. Never use real student names or IDs.

That is 39 videos, about 2,300 frames at 2 per second, and 12 in-app scans.

**What passes** (all must hold):

1. **0 silent errors** across every frame, Python reference, for each variant separately.
2. **Uncut videos:** every frame that shows both copies' markers is refused as `UncutSheet`; every frame that reads
   matches one copy's label (the filled top or the blank bottom) with 0 silent errors.
3. **Phone parity:** the Dart engine run on all uncut frames and at least 300 others refuses every frame Python refuses
   and reads the rest identically.
4. **Gate replay:** the half-page videos, downscaled to preview size, never make the gate fire on a frame Python reads
   with a silent error (there should be none), and it fires in at least half of the videos.
5. **In-app stack:** every one of the 12 halves is saved to the right student with the right answers or a flag.
6. **Marker fit:** every constructed mix (outer corners of an uncut page) is refused; on the half-page videos the fit
   distribution is recorded, and at most 2% of otherwise-readable frames are refused by the fit check (`marker_fit`).

**Reported, not pass/fail:** read rate (the full-page corpus read 51%; below 36% the owner decides whether to ship),
flag rate, refusals by reason, fire count. Then the A/B rule picks A or B. If variant A itself fails, 2 per page doesn't
ship, and the failure is debugged like any silent error.

The 4-per-page gate is the same with 12 quarter sheets of a 10-item quiz (A/B only if B won at 2 per page), 3 uncut pages
with all four copies, and the same pass list.

## Known risks

- **Letters lose.** Likely, given where fill scores sample. The cost is only the board's look; the fallback is today's.
- **Teachers tear rather than cut.** The torn sheet in the gate tests one. A rough tear that eats into a marker is a
  retake ("show all four corner squares"), not a misread.
- **Stacks of halves.** The gate re-arm after 2.5 s without markers is untested on real stacks (ADR-0005); smaller
  sheets swap faster. The in-app stack scan in the gate shows how bad it is; fixing it is separate work.
- **Same-quiz fold-over** (ADR-0001 limit 1) is unchanged and as likely with halves: one half folded over another
  student's half of the same quiz. Not detectable by ids; the marker-fit check does not claim to catch it (a fold-over can line up exactly).
- **Letter paper.** Philippine schools often use short (Letter) or long bond paper. Multi-up is A4 only in this
  phase (owner question 1).
- **Older app builds** cannot scan format-2 quizzes from a restored backup (they are left out, not misread).
- **Quarter sheets** at 105 mm wide hold IDs up to 6 digits (A to D); the board shows 8.
- **Panel space.** The teacher note may need a lower character limit on 2 and 4 per page.

## Left to the builder

File structure inside the named files, how the per-format geometry is stored in layout, exact dash pattern and icon,
exact panel text sizes within the stated bounds, and how the kit names its files beyond the patterns above.

## Calls made without the owner's explicit say

- Refuse an uncut photo whenever two copies' markers are in view; read it only when exactly one copy is in view.
- The marker-fit check (format 2 only), refusing above 2.0 mm.
- Bubbles stay 4.5 mm at today's pitches; markers stay 12 mm at 8 mm margin.
- Multi-up is A4 only.
- Format 2 only for `per_page` 2 and 4; full-page quizzes stay format 1, byte for byte.
- Letters are a constant decided by the A/B, not a teacher option, and apply to multi-up sheets only.
- The A/B margins (flag rate +2 points, read rate −5 points) and the 0.35 and 0.55 greys.
- Default stays 1 per page until the gate passes; then 2 when it fits.
- 4 per page hidden until its own gate; quarter ID limit 6 digits (A to D).
- A choice that stops fitting moves to the largest that fits, with a visible line.
- The quarter header layout, and a lower note limit where the panel is smaller.
- The read-rate floor of 36% as the point where the owner decides.

## Questions only the owner can answer

1. Multi-up on Letter (short bond) or long bond (8.5 × 13 in) paper too? Half Letter holds about 16 A to D items.
2. Once 2 per page passes, should it be the default for quizzes that fit?
3. Which phones film the gate (the corpus used one)? A second, cheaper Android would make the result stronger.
4. Letters on full-page sheets too, if B wins? (This design applies them to 2 and 4 per page only.)

## Owner's answers (2026-11-26)

1. A4 only for now. Letter and long bond come after the gate passes.
2. Yes: once 2 per page passes its gate, it is the default for quizzes that fit.
3. The owner's Realme RMX3393 films the gate; a second, cheaper Android is welcome if one is available.
4. No letters on full-page sheets in this phase, even if B wins; that needs its own paper test.

## A/B synthetic results (2026-11-26)

`engine/tools/letters_ab.py --n 300 --seed 1`: the plan's half-page quiz (20 A to D items + student ID, 2 per page),
rendered at 200 dpi, 300 `--realism hard` photos (2000 × 1500) per variant, `fill(..., hard=True)` (about 10% of
items get a faint, double or erased mark the engine must flag). Every variant uses the same fill plans and the same
photo distortions. `empty_spread` is the std of the fill scores of untouched bubbles over the photos that read.

| variant | silent_errors | flag_rate | read_rate | empty_spread | empty mean |
|---------|--------------:|----------:|----------:|-------------:|-----------:|
| A       | 1             | 0.0988    | 0.8867    | 0.0126       | 0.032      |
| B0.35   | 2             | 0.1011    | 0.8867    | 0.0198       | 0.079      |
| B0.55   | 2             | 0.1033    | 0.8867    | 0.0249       | 0.107      |

**Result: no grey survives, so B is out and A goes to paper alone.** `LETTERS_IN_BUBBLES` stays false, and
`LETTER_DARKNESS` stays at 0.55, unused while it is false. The owner is to be told with these numbers.

Every silent error is a planted *faint* mark that was read as a confident blank:
- Photo 259, q14 (B only, at both greys): in A, the faint D scores 0.112, above the ghost line (0.103), so it is
  flagged as ambiguous. With letters, the empty bubbles score 2.5 to 3.3 times higher, which lifts the ghost line to
  0.144 at 0.35 and 0.169 at 0.55. The same mark (0.117 / 0.139) now falls below it and reads as blank. This is the
  failure "Why it is a risk" predicted.
- Photo 187, q2 (all three variants, A too): the faint mark scores 0.044, under the ghost line (0.101) even with no
  letters. This is a limit of hard synthetic realism on faint marks that predates letters. It is not a letters effect,
  and it is open for its own look before the paper gate.
