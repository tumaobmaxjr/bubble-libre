# Half-page sheets (Phase C) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Print two answer sheets per A4 page, cut in half, and read each half with 0 silent errors; refuse uncut
photos; settle letters-in-bubbles by A/B test; then four per A4.

**Architecture:** A new template format 2 records the cut sheet as the page plus how it is printed (`per_page`) and
whether bubbles carry letters. Layout gets a second geometry for `per_page` 2 (later 4); format 1 output stays byte for
byte. The engine adds two refusals for format-2 templates only: `UncutSheet` for repeated markers, and a marker-fit
check against mixed copies (`MarkerFit`). Python first, then the Dart port held to parity by exported fixtures, then the app's print
and New quiz, then the paper kit, then the real-paper gate that switches the feature on.

**Tech Stack:** Python 3 + OpenCV + pytest (`engine/`), Flutter/Dart + opencv_dart + `pdf` (`app/`). No new dependencies.

**Spec:** `docs/superpowers/specs/2026-11-26-half-page-sheets-design.md`. Read it first; every value below comes from it.

**Run:** Python from `engine/` with `.venv/bin/python -m pytest <path> -v` (a worktree has no venv: create one outside
the repo or use the main checkout's `engine/.venv`). Flutter from `app/` with
`~/development/flutter/bin/flutter test <path>`, after
`export PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=~/development/jdk-21`. App fixtures come only from
`engine/tools/export_app_fixtures.py` (and the other `export_*` tools), never by hand. 9 GB of RAM: at most two workers.

## Global Constraints

- 0 silent errors. The phone may flag or refuse more than Python, never less.
- Old quizzes keep their stored template and read and reprint exactly as now. A spec with no `per_page` or `per_page: 1`
  lays out as today's format 1, byte for byte.
- Markers stay ArUco `DICT_5X5_1000`, 12 mm, 8 mm margin, carrying the quiz number; all 4 required (ADR-0001).
  Random quiz numbering is untouched.
- Bubble 4.5 mm, pitch 6.5 × 6.0 mm, and every engine constant (`SEARCH_MM`, `FAR_SHIFT_MM`, thresholds) unchanged.
- Format 2 = format 1 + required `"print": {"paper": "a4", "per_page": 2|4}` + optional `"bubble": {"letters": bool}`.
  Both engines accept formats 1 and 2 only.
- New engine checks (`UncutSheet` message mapping, `MarkerFit`) run for `per_page` > 1 only.
- Marker-fit bound: refuse when any of the 16 marker corners lands more than **2.0 mm** from its template position.
- Copy, exactly: "Cut the sheet in half first" / "Show one sheet at a time"; 4 per page: "Cut the page into 4 first".
- New ink at least 7 mm from any bubble centre.
- Multi-up is A4 only. The New quiz control stays behind `multiUpSheets = false` until Task 10 passes; 4 per page stays
  hidden until Task 12 passes.
- Offline: no network use, no new permission.
- Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. A photo of an uncut page where only the page's outer four corner markers are detected (middle ones lost to glare)
   must be refused as `MarkerFit` (retake wording: its markers don't repeat), never read: Task 3 (`test_uncut_page_outer_corners_only_refused`), Task 6 (parity).
2. An old format-1 quiz after the update reads, lays out and prints exactly as before: Task 5 (fixture re-export shows
   no diff), Task 7 (`format-1 sheet PDF is unchanged`).
3. A half cut 5 mm off the line, photographed on a dark desk, reads correctly or is refused, never read wrongly:
   Task 2 (`test_sloppy_cut_on_dark_desk_reads_or_refuses`).
4. Two properly cut halves of the same quiz lying side by side in one photo are refused by both engines with the
   "Cut / Show one sheet at a time" card, not read: Task 3 (`test_two_cut_halves_side_by_side_refused`), Task 6.
5. A teacher who picks 2 per page and then adds questions or ID digits until it no longer fits sees the choice move
   to 1 per page with the "Changed to…" line, and never gets a sheet in a format they didn't see: Task 8.

---

## Phase C1: two per A4

### Task 1: Format 2 and the half-page layout (Python) — Opus

**Files:**
- Modify: `engine/bubblelibre/template.py` (formats, `Template` fields), `engine/bubblelibre/layout.py` (geometry per `per_page`)
- Modify: `GLOSSARY.md` (add **Cut sheet** and **Sheets per page**; Template entry mentions format 2)
- Create: `docs/adr/0009-multi-up-sheets.md` (Status: Proposed; decisions from the spec's "Decisions" and "Template format")
- Test: `engine/tests/test_layout.py`, `engine/tests/test_format2.py` (create)

**Interfaces:**
- Produces: `template.FORMATS = (1, 2)`; `Template.per_page: int = 1`, `Template.letters: bool = False`.
  `layout.LETTERS_IN_BUBBLES = False`; `layout_sheet(spec)` reads `spec["per_page"]` (1, 2; 4 raises
  `LayoutError("4 per page is not available yet")` until Task 11) and an optional `spec["letters"]` override.
  `per_page` 2 with `paper` other than `"a4"` raises `LayoutError("2 per page is only on A4 paper")`.

- [ ] **Step 1: Write the failing tests**
  - `test_format1_layouts_unchanged`: for each `engine/sheets/*.json` and the specs in `app/test/fixtures/random_layouts.json`, `layout_sheet(spec)` equals the stored expected template exactly.
  - `test_half_page_is_format_2`: `per_page: 2` gives `format == 2`, `page == {"width_mm": 210, "height_mm": 148.5}`, `print == {"paper": "a4", "per_page": 2}`, ID block at x 30, y 56, name field `{x 20, y 26, w 170, h 10}`.
  - `test_half_page_capacity_table`: the spec's 2-per-page table, exactly (digits 4, 6, 8, 10, 12 × T/F, A to C, A to D, A to E); T/F at 4 digits is 50.
  - `test_half_page_first_row_and_bottom`: every answer block's first row y is 67, every bubble centre y ≤ 122.25, columns start ≥ ID right edge + 8.
  - `test_multi_up_needs_a4`, `test_per_page_4_not_yet`, `test_per_page_must_be_1_2_or_4`.
  - `test_format_2_round_trips`: `from_dict(layout_sheet(spec))` has `per_page == 2`, `letters` as the spec override; `from_dict` of format 3 raises `TemplateError`; format 2 without `print` raises.
- [ ] **Step 2: Run, expect failures:** `.venv/bin/python -m pytest tests/test_layout.py tests/test_format2.py -v`
- [ ] **Step 3: Implement.** One geometry record per `per_page` (page size, `Y_TOP`, first-column x as "ID right edge + `COLUMN_GAP`", name field); per_page 1 keeps today's constants and code path. Half page: `Y_TOP` 52 (titles at y 55, first row 67). Write `print` and `bubble.letters` only in format 2.
- [ ] **Step 4: Run, expect PASS**, then the whole suite: `.venv/bin/python -m pytest -q`
- [ ] **Step 5: Commit** `feat(engine): template format 2 and the half-page layout`

### Task 2: Render cut sheets, A4 pages and letters; synthetic photos (Python) — Sonnet

**Files:**
- Modify: `engine/bubblelibre/render.py`, `engine/bubblelibre/synth.py`, `engine/bubblelibre/cli.py` (`render --page` writes the A4)
- Test: `engine/tests/test_render_multi_up.py` (create)

**Interfaces:**
- Consumes: Task 1's format-2 templates.
- Produces: `render(t, dpi) -> np.ndarray` (one cut sheet; with `t.letters`, option letters inside answer bubbles and digits inside ID bubbles, grey `LETTER_DARKNESS` (module constant, default 0.55), cap height 2.0 mm, centred, and no option column headers). `render_page(t, dpi) -> np.ndarray` (A4 with `t.per_page` copies and dashed cut lines with "Cut here"). `synth.photograph(...)` accepts either.

- [ ] **Step 1: Failing tests**
  - `test_half_sheet_scans_back` (seeds 0–4, `--realism basic` and `hard`): filled half sheet photographed reads its label with 0 silent errors.
  - `test_render_page_has_two_copies_and_a_cut_line`: `render_page` is 210 × 297 mm at the dpi; `detect_markers` finds 8 markers, each id twice.
  - `test_cut_line_never_adds_a_marker` at 100, 200, 300 dpi.
  - `test_letters_variant_scans_back_blank_and_filled`: with `letters=True`, a blank sheet reads all blank with only the `student_id` blank flag; a filled one reads its label.
  - `test_sloppy_cut_on_dark_desk_reads_or_refuses`: crop the half 5 mm into the other half, then 5 mm short of the cut line, paste on a dark (value 40) background, photograph with `hard` realism (20 seeds): each photo either reads with 0 silent errors or raises `ScanError`.
  - `test_upside_down_half_reads`: `rotate180=True` reads.
- [ ] **Step 2: Run, expect failures:** `.venv/bin/python -m pytest tests/test_render_multi_up.py -v`
- [ ] **Step 3: Implement** `render` letters and `render_page`; synth uses `render` for cut sheets.
- [ ] **Step 4: Run, expect PASS**; full suite.
- [ ] **Step 5: Commit** `feat(engine): render half sheets, A4 pages with cut lines, letters`

### Task 3: Refuse uncut photos (Python) — Opus

**Files:**
- Modify: `engine/bubblelibre/scan.py`, `engine/bubblelibre/cli.py` (message), `engine/bubblelibre/evaluate.py` (reports `max_marker_fit_mm` over read photos and refusals by reason: `uncut`, `marker_fit`, ...)
- Test: `engine/tests/test_uncut.py` (create)

**Interfaces:**
- Produces: `class UncutSheet(ScanError)` with message "Cut the sheet in half first" (`per_page` 4: "Cut the page into 4 first"). `MAX_MARKER_FIT_MM = 2.0`. `marker_fit_mm(t: Template, markers: list[tuple[int, np.ndarray]], H: np.ndarray) -> float` (largest distance, in mm, of the 16 detected corners mapped by `H` from their template positions). `identify_template` raises `UncutSheet` for repeated ids when the decoded id is a known template with `per_page > 1`; otherwise its old message. `marker_homography(t, markers) -> (H, used markers)` (alignment's fit, shared with the corpus calibration). `align` computes `marker_fit_mm` for `per_page > 1` only and raises `class MarkerFit(ScanError)` above the bound, with the can't-read wording "the corner squares don't fit one sheet (N mm off); retake with all four corner squares in view": the photo shows no repeated marker, so "Cut first" could be wrong (a badly detected marker on a cut half). `ScanResult.marker_fit_mm` carries the value (None on format 1).

- [ ] **Step 1: Failing tests**
  - `test_uncut_page_photo_is_refused_cut_first`: `photograph(render_page(t))` raises `UncutSheet`.
  - `test_uncut_page_outer_corners_only_refused`: same, with the middle four markers painted white before photographing: raises `MarkerFit`.
  - `test_every_mix_of_copies_fails_marker_fit`: on marker corner coordinates of a flat page (and the same through a strong perspective), every 4-marker combination drawn from ≥ 2 copies has `marker_fit_mm > 6.0`, and every single copy `< 0.3` (2 copies; then 4 copies with a format-2 quarter template built by hand in the test, since layout refuses 4 until Task 11).
  - `test_one_copy_in_view_reads_like_cut_half`: photo of an uncut page cropped to the top copy plus 10 mm reads the top copy's label.
  - `test_two_cut_halves_side_by_side_refused`: two filled halves of one quiz pasted side by side: `UncutSheet`.
  - `test_full_page_skips_marker_fit`: for a format-1 template, `align` never calls the check (monkeypatch it to raise) and every existing full-page test still passes.
  - `test_marker_fit_on_corpus_frames`: over the corpus photos that read (frames are in the git-ignored `corpus/frames/`), print the fit distribution and assert at most 2% of read frames exceed `MAX_MARKER_FIT_MM` (skip with a message if absent). This check runs on full-page frames only to calibrate; it never refuses a format-1 sheet. Report the numbers in the commit message. (The first plan said `max ≤ 0.7`; real frames measured median 0.88 mm, max 12.2 mm: see the spec's "The marker-fit check".)
- [ ] **Step 2: Run, expect failures:** `.venv/bin/python -m pytest tests/test_uncut.py -v`
- [ ] **Step 3: Implement** as the Interfaces say; the check measures all 16 corners, not only RANSAC inliers.
- [ ] **Step 4: Run, expect PASS**; full suite; `bubblelibre eval corpus/frames corpus/template.json` still reports 0 silent errors and unchanged counts.
- [ ] **Step 5: Commit** `feat(engine): refuse uncut pages and mixed copies on multi-up sheets`

### Task 4: Letters A/B, synthetic round (Python) — Opus

**Files:**
- Create: `engine/tools/letters_ab.py`
- Modify: `docs/superpowers/specs/2026-11-26-half-page-sheets-design.md` (append "A/B synthetic results": the table and which grey goes to paper)
- Test: `engine/tests/test_letters_ab.py` (create)

**Interfaces:**
- Consumes: `render(t)` with `letters`, `render.LETTER_DARKNESS`, `synth.photograph(..., realism="hard")`, `evaluate`.
- Produces: `letters_ab.run(n: int, seed: int) -> dict[str, dict]` keyed `"A"`, `"B0.35"`, `"B0.55"`, each with `silent_errors`, `flag_rate`, `read_rate`, `empty_spread` (std of empty-bubble fill scores). CLI `.venv/bin/python tools/letters_ab.py --n 300 --seed 1` prints a table and writes `letters_ab.json` (not committed).

- [ ] **Step 1: Failing test** `test_letters_ab_runs_small`: `run(5, 0)` returns the three keys with all four metrics, and the same fill plans across variants (same labels).
- [ ] **Step 2: Run, expect failure:** `.venv/bin/python -m pytest tests/test_letters_ab.py -v`
- [ ] **Step 3: Implement**; run `--n 300`; apply the spec's step-1 rule (drop a grey with any silent error; the darkest survivor goes to paper; if none, B is out). Set `render.LETTER_DARKNESS` to the chosen grey.
- [ ] **Step 4: Run, expect PASS**; full suite.
- [ ] **Step 5: Commit** `test(engine): letters-in-bubbles synthetic A/B` with the table in the message.

### Task 5: Port format 2 and the half-page layout to Dart — Opus

**Files:**
- Modify: `app/lib/sheet/template.dart`, `app/lib/sheet/layout.dart`, `engine/tools/export_app_fixtures.py` (half-page specs, random specs with `per_page` 1 and 2)
- Test: `app/test/sheet/layout_parity_test.dart`, `app/test/sheet/template_parity_test.dart`

**Interfaces:**
- Consumes: Task 1.
- Produces: `templateFormats = {1, 2}`; `Template.perPage` (int, 1 for format 1), `Template.letters` (bool); `lettersInBubbles` const (same value as Python's `LETTERS_IN_BUBBLES`); `layoutSheet(spec)` with `per_page`, same errors and messages as Python. Including: a spec with a `letters` key and `per_page` 1 (or none) raises "letters are only on 2 or 4 per page".

- [ ] **Step 1:** Re-export fixtures: `.venv/bin/python tools/export_app_fixtures.py`, then `git diff --exit-code -- app/test/fixtures/sheet_*.json` must show **no change** to existing format-1 fixtures (new files only). Add parity tests: `half-page specs lay out like the engine`, `random per_page specs lay out like the engine`, `format 2 templates expand like the engine`, `format 3 is refused`.
- [ ] **Step 2: Run, expect failures:** `flutter test test/sheet/layout_parity_test.dart test/sheet/template_parity_test.dart`
- [ ] **Step 3: Implement** the port.
- [ ] **Step 4: Run, expect PASS**, then `flutter test` (all).
- [ ] **Step 5: Commit** `feat(app): template format 2 and half-page layout, at parity`

### Task 6: Port the uncut refusals and the capture-gate hint to Dart — Opus

**Files:**
- Modify: `app/lib/engine/engine.dart` (`UncutSheet`), `app/lib/engine/phone/pipeline.dart`, `app/lib/engine/phone/capture_gate.dart`, `engine/tools/export_photo_fixtures.py` (half-sheet photos, uncut photos, outer-corners-only photo, two halves side by side, one-copy-in-view photo, each with Python's result)
- Test: `app/test/engine/photo_parity_test.dart`, `app/test/engine/capture_gate_test.dart`

**Interfaces:**
- Consumes: Task 3 (`UncutSheet`, `MAX_MARKER_FIT_MM`, `marker_fit_mm`).
- Produces: `class UncutSheet extends ScanFailure` and `class MarkerFit extends ScanFailure` (messages as Python; `MarkerFit` shows the "Can't read this sheet" card, not the Cut card); `double markerFitMm(Template t, List<(int, List<Offset>)> markers, cv.Mat h)`; `const maxMarkerFitMm = 2.0`; `CaptureGate.cutFirst = 'Cut the sheet in half first'`.

- [ ] **Step 1: Failing tests**
  - `photo_parity_test.dart`: `half sheets read like the reference engine`; `every photo Python refuses as UncutSheet the phone refuses as UncutSheet` (uncut, two halves side by side); `every photo Python refuses as MarkerFit the phone refuses` (outer corners only; the phone may answer MarkerFit or UncutSheet, never read it); `one copy in view reads like Python`.
  - `capture_gate_test.dart`: `a frame with the same marker id twice never fires and hints cutFirst` (8 markers, steady and sharp, fed 5 times: no fire, `hint == CaptureGate.cutFirst`); `after the uncut page is cut, the half fires normally`; existing corpus replay test unchanged.
- [ ] **Step 2: Run, expect failures:** `flutter test test/engine/photo_parity_test.dart test/engine/capture_gate_test.dart`
- [ ] **Step 3: Implement.** In the gate, a frame with repeated ids clears the steady run like a missing marker does.
- [ ] **Step 4: Run, expect PASS**; `flutter test` (all).
- [ ] **Step 5: Commit** `feat(app): refuse uncut pages on the phone; gate waits and asks to cut`

### Task 7: Print two per A4 — Sonnet

**Files:**
- Modify: `app/lib/sheet/pdf.dart`, `app/lib/widgets/sheet_preview.dart`, `engine/tests/test_app_pdf.py`
- Test: `app/test/sheet/pdf_test.dart`

**Interfaces:**
- Consumes: `Template.perPage`, `Template.letters`, existing `SheetInfo`, `newInkMm`.
- Produces: `sheetPdf(t, info)` unchanged signature: for `t.perPage > 1` the page is A4 with the cut sheet drawn `perPage` times plus cut lines; for format 1, the same bytes as before. Writes `app/build/test-half.pdf` for the Python round trip.

- [ ] **Step 1: Failing tests**
  - `format-1 sheet PDF is unchanged`: bytes of `sheetPdf` for the 50-question fixture equal a golden saved from `master` before this task.
  - `half-page PDF is A4 with two identical copies and a dashed cut line at 148.5 mm`.
  - `half-page header, panel and legend keep 7 mm from every bubble centre` (via `newInkMm`, both copies, 4 and 12 digits).
  - `a 160-character note fits the half-page panel at 12 digits at ≥ 2.0 mm cap, or the counter limit for 2 per page is lowered to what fits` (the test pins whichever number the builder finds, never truncation).
  - Python `test_app_half_pdf_each_half_scans_blank` (render each half of `test-half.pdf` with pdftoppm, crop at 148.5 mm, scan: all blank, one `student_id` blank flag) and `test_app_half_pdf_uncut_refused` (the whole page raises `UncutSheet`), plus exactly 4 markers per half at 100–300 dpi.
- [ ] **Step 2: Run, expect failures:** `flutter test test/sheet/pdf_test.dart`, then `.venv/bin/python -m pytest tests/test_app_pdf.py -v`
- [ ] **Step 3: Implement**: header at the full page's coordinates; panel x from max(86, last ID centre + 8) to 188, y 37 to 51; cut line #5A5F65 0.4 mm dashed with scissors and "Cut here"; letters only when `t.letters`. Preview shows one cut sheet.
- [ ] **Step 4: Run, expect PASS**; look at the rendered `test-half.pdf` page yourself and say so in the report.
- [ ] **Step 5: Commit** `feat(app): print two answer sheets per A4 with a cut line`

### Task 8: "Sheets per A4 page" and the Cut card — Sonnet

**Files:**
- Modify: `app/lib/widgets/quiz_form.dart`, `app/lib/screens/new_quiz_screen.dart`, `app/lib/screens/edit_quiz_screen.dart`, `app/lib/widgets/scan_cards.dart`, `app/lib/screens/scan_flow.dart`, `app/lib/screens/key_screen.dart` (UncutSheet on key scan shows the same words)
- Test: `app/test/screens/new_quiz_screen_test.dart`, `app/test/screens/edit_quiz_screen_test.dart`, `app/test/screens/scan_flow_test.dart`, `app/test/screens/scan_failure_test.dart`

**Interfaces:**
- Consumes: `layoutSheet` with `per_page`; `UncutSheet`.
- Produces: `const multiUpSheets = false` (top of `quiz_form.dart`); view model `int perPage` (stored as spec `per_page`, omitted when 1), `bool fitsPerPage(int n)`, `String perPageNote`; card `CutFirst` (title "Cut the sheet in half first", line "Show one sheet at a time"; 4 per page title "Cut the page into 4 first").

- From Task 6: fill `CaptureGate.multiUpIds` with the quiz ids of the phone's per_page > 1 templates (with the `multiUpSheets` flag), so the gate says "Cut the sheet in half first" for those and "Show one sheet at a time" otherwise. Show the Cut card for `UncutSheet` (today it shows the generic Can't-read card). Test both.
- From Task 7: for 2 per page the note counter uses `halfNoteLimit` (60) instead of 160, and the form refuses a note when `halfNoteFits(template, note)` is false (some glyphs like % are wider than W), with a plain message. Test both, including changing an existing quiz from 1 to 2 per page with a long note.
- [ ] **Step 1: Failing tests** (run with `multiUpSheets` overridden to true in tests)
  - `per page shows 1 and 2, not 4`; `default is 1`.
  - `2 is disabled with the reason when 34 A to D questions are chosen` (note text from layout, e.g. "1 per page fits up to 88, 2 up to 30…").
  - `choosing 2, then raising questions past its limit moves to 1 and shows "Changed to 1 per page: …"`; same for raising digits to 12 with A to E past 10 questions.
  - `on Letter paper 2 is disabled with "Only on A4 paper"`.
  - `per page is locked on Edit quiz once printed or scanned`.
  - `a spec with per page 1 has no per_page key` (keeps old specs and layouts identical).
  - `UncutSheet shows the Cut card, saves nothing, does not pause, signals once per sheet`.
  - `with multiUpSheets false, New quiz shows no per page control`.
- [ ] **Step 2: Run, expect failures:** `flutter test <those files>`
- [ ] **Step 3: Implement** to the board (`NewQuizOpen.dc.html`, More options); 48 dp targets; screen-reader labels state the disabled reason.
- [ ] **Step 4: Run, expect PASS**; `flutter test` (all); goldens regenerated and looked at.
- [ ] **Step 5: Commit** `feat(app): Sheets per A4 page on New and Edit quiz; Cut the sheet card`

### Task 9: The half-page paper kit — Sonnet

**Files:**
- Modify: `engine/bubblelibre/kit.py`, `engine/bubblelibre/cli.py`, `engine/bubblelibre/evaluate.py`, `.gitignore` (`corpus/half/*.pdf`, `corpus/half/*.mp4`, `corpus/half/frames/`)
- Create: `engine/sheets/half-20-abcd.json` (20 A to D, 6-digit IDs, `per_page: 2`)
- Test: `engine/tests/test_kit.py`

**Interfaces:**
- Consumes: `render_page`, `fill_plan`, `UncutSheet`, `marker_fit_mm`.
- Produces: `write_kit(spec_path, out, count, seed, per_page=1, letters="off", uncut=0)`; CLI `bubblelibre kit sheets/half-20-abcd.json kit-half --count 12 --letters both --uncut 3 --seed 7`. Outputs: `template-A.json`, `template-B.json` (different quiz numbers), `blank.pdf` (A4 2-up, both variants), `filled.pdf` (A4 2-up pages of pre-filled halves), `uncut.pdf`, `how-to.pdf` and `KIT.md` with the spec's filming steps, labels `sNN.json` (with `"variant"`) and `uNN.json` with `"copies": [top_label, blank_label]`. Sheets 1 and 7 are hand-shaded; the guide names which halves to cut 4 mm high, 4 mm low, and tear. `evaluate` counts a photo with `copies` as correct if it matches any copy, reports `uncut_read` (photos whose detected markers repeat an id yet were read: must be 0), `max_marker_fit_mm`, and splits every metric by `variant`. `bubblelibre eval` accepts several template files (A and B have different quiz numbers).
- From the Task 3 review (`F4`, `F5`): (a) `evaluate_dir` falls back to `photo.parent.parent / (prefix + ".json")` for labels, and `cmd_eval` exits non-zero saying so when `photos == 0` or any photo had no label (today `eval corpus/frames ...` passes with 0 photos). (b) `align` and `scan` take keyword-only `max_marker_fit_mm=MAX_MARKER_FIT_MM`; `evaluate_dir` scans with `math.inf`, counts a frame over the bound as `refusals["marker_fit"]` and `marker_fit_otherwise_readable`, grades it in a separate shadow report (would it have been a silent error?), and reports `marker_fit_refused_share = otherwise_readable / (read + otherwise_readable)` plus fit median/p95/p99/max. Production refusals unchanged. Tests: `test_eval_refuses_zero_photos`, `test_eval_shadow_counts_otherwise_readable_marker_fit`.
- Owner's request (2026-11-27): the kit also covers the glare check merged in `ff7072b`. Add a short "Glare" part to `KIT.md` and `how-to.pdf`: film the filled sheets under a ceiling light with a visible shine on the paper, near a window in direct light, and under yellow light, with sheets that include faint shading. These are half and full-page sheets, labelled like the others (`gNN.json`, with `"light": "shine" | "window" | "yellow"`). `evaluate` reports them as their own group: read rate, flag rate, refusals, silent errors (must be 0), so we learn how often the glare check refuses real photos. Test: `test_eval_reports_glare_group`.
- [ ] **Step 1: Failing tests** `test_half_kit_writes_both_variants_and_uncut_pages`, `test_kit_labels_match_filled_pages` (scan each half of `filled.pdf` rendered at 200 dpi: reads its label), `test_eval_copies_label_accepts_either_copy`, `test_eval_reports_by_variant`.
- [ ] **Step 2: Run, expect failures:** `.venv/bin/python -m pytest tests/test_kit.py -v`
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run, expect PASS**; generate the kit into `corpus/half/` (PDFs, videos and frames not committed; labels, templates and KIT.md committed) and hand the owner the PDFs and `KIT.md`.
- [ ] **Step 5: Commit** `feat(engine): half-page photo kit with A/B variants and uncut pages`

### Task 10: The 2-per-page paper gate — owner prints and films; Opus evaluates

**Files:**
- Create: frames in `corpus/half/frames/` (not committed, per ADR-0007 practice), `engine/tools/export_gate_fixtures.py` run on the half videos
- Modify: `docs/adr/0009-multi-up-sheets.md` (Accepted, with the numbers), `docs/adr/0005-per-sheet-adaptive-classification.md` (note: gate replay on half sheets), `engine/bubblelibre/layout.py` and `app/lib/sheet/layout.dart` (`LETTERS_IN_BUBBLES` / `lettersInBubbles` per the A/B rule), `app/lib/widgets/quiz_form.dart` (`multiUpSheets = true`, default per the owner's answer)

- [ ] **Step 1:** Owner prints, cuts and films per the spec's procedure (39 videos, 12 in-app scans). Builder runs `bubblelibre frames` on each video into `corpus/half/frames/`.
- [ ] **Step 2:** `bubblelibre eval corpus/half/frames corpus/half/template.json (one variant: letters are out per Task 4)` → pass items 1, 2, 6 of the spec (0 silent errors per variant; `uncut_read == 0`; every constructed mix refused; the fit distribution recorded and at most 2% of otherwise-readable frames refused as `marker_fit`).
- [ ] **Step 3:** Export ≥ 300 frames plus all uncut frames as phone fixtures; `flutter test test/engine/photo_parity_test.dart` → pass item 3.
- [ ] **Step 4:** Export the half videos as gate fixtures at preview size; `flutter test test/engine/capture_gate_test.dart` with them added → pass item 4 (no fire on a wrongly read frame; fires in ≥ half the videos).
- [ ] **Step 5:** Check the owner's 12 in-app scans against the labels → pass item 5.
- [ ] **Step 6:** Apply the A/B rule; set the letters constant in both engines and re-run Tasks 5 and 7's parity and PDF tests. Report read rate, flag rate, refusals by reason and fire count for A and B.
- [ ] **Step 7:** If everything passes, set `multiUpSheets = true`, record the numbers in ADR-0009 (Accepted), commit `feat: two sheets per A4 page, passed the paper gate`. If not, leave the flag off, record the failure in ADR-0009 and stop: the owner decides.

## Phase C3: four per A4 (after Task 10 passes)

### Task 11: Quarter sheets — Opus

**Files:** `engine/bubblelibre/layout.py`, `app/lib/sheet/layout.dart`, `app/lib/sheet/pdf.dart`, `app/lib/widgets/quiz_form.dart`, `engine/bubblelibre/kit.py`, their tests, fixtures re-exported.

**Interfaces:** `per_page: 4` lays out a 105 × 148.5 cut sheet (ID block x 19, first row y 57, titles y 45, name field y 22 h 8, panel y 31 to 40, bubble centres x ≤ 97), at most **10** questions; quarter header per the spec. `const quarterSheets = false` hides option 4 until Task 12.

- [ ] Tests: `test_quarter_capacity`: 10 items for T/F and A to C up to 7 digits, A to D up to 6, A to E up to 5; 11 questions raise `LayoutError`. `test_quarter_uncut_page_refused_cut_into_4` and the every-mix test on real quarter layouts. Dart parity for both. PDF: four copies, two cut lines, 7 mm rule, note limit for 4 per page pinned. UI: `4 is disabled with "4 per page holds IDs up to 6 digits"`. Kit: `--per-page 4`. Red, implement, green, commit `feat: four answer sheets per A4 (behind a flag)`.

- From the Task 7 review (/tmp/claude-1000/-home-max-orca-workspaces-bubble-libre-hp-t7/3e196359-20f6-42e0-94bf-5e58c2c2bfab/scratchpad/task7-review.md): the 4-per-page PDF code is untested and wrong today: panelX lies past the right edge at 105 mm wide, the header is full-width, and the "Cut here" label sits on the vertical cut. Fix and test all three, both cut lines, and 7 mm clearance on all four copies.

### Task 12: The 4-per-page paper gate — owner prints and films; Opus evaluates

Same as Task 10 with 12 quarter sheets of a 10-item quiz (letters only if B won), 3 uncut pages showing all four copies, and the same pass list. If it passes: `quarterSheets = true`, ADR-0009 updated, commit `feat: four sheets per A4 page, passed the paper gate`.

---

## Questions a builder would otherwise guess (answered here or in the spec)

- *Does a full-page quiz become format 2?* No; only `per_page` 2 and 4 (Task 1).
- *Does the engine read differently for letters?* No; same scoring, the A/B decides if letters print (Task 4, spec).
- *Where do capacity numbers come from in the UI?* From `layoutSheet`, never a table (Task 8).
- *Is reading one copy of an uncut page allowed?* Yes, when exactly one copy's markers are in view (spec "Uncut photos").
- *Does the marker-fit check run on old quizzes?* No (Task 3 `test_full_page_skips_marker_fit`).
- *Is the digit stepper limited by the format?* No; the format is disabled instead (spec D6).
