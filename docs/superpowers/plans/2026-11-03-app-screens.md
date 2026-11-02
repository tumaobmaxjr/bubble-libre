# BubbleLibre app screens Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. For screen work also use frontend-design:frontend-design.

**Goal:** The whole v1 flow from the spec runs in a Flutter app (make a quiz, print it, set the key,
load a class list, scan, check flags, see results, save CSV), with scanning behind an `Engine`
interface that a stub fills until the phone engine plan replaces it.

**Architecture:** One Flutter app in `app/`. Pure-Dart ports of the template, layout, PDF and grading
logic, each held to parity with the Python reference engine by fixture tests. Storage in SQLite
(drift). Screens use plain `Navigator` routes and Riverpod providers. Camera and engine sit behind
interfaces so every screen is testable with fakes and golden screenshots.

**Tech Stack:** Flutter stable (installed at `~/development/flutter`, put `~/development/flutter/bin`
on `PATH`), Dart, `flutter_riverpod`, `drift` + `drift_flutter` (dev: `drift_dev`, `build_runner`),
`camera`, `pdf`, `printing`, `csv`, `file_picker`, `share_plus`, `path_provider`. Add packages
with `flutter pub add`; never hand-pick old versions. Python reference engine in `engine/`
(`engine/.venv`) for fixtures and the PDF cross-check (`pdftoppm` is installed).

**Spec:** `docs/superpowers/specs/2026-11-03-bubblelibre-v1-app-design.md`. Also read `GLOSSARY.md`,
`docs/adr/` (0001, 0003, 0004, 0005, 0006), `engine/README.md`, and the approved look:
`.superpowers/brainstorm/109536-1793651559/content/app-look-v2.html` (open it in a browser).

## Global Constraints

- Offline by construction: `app/android/app/src/main/AndroidManifest.xml` has no `INTERNET`
  permission (debug/profile manifests may keep Flutter's dev-only one); no analytics, no network
  packages, fonts bundled as assets (no `google_fonts` runtime fetching).
- Zero silent errors: the app never shows a score for a student with an unchecked flag on a scored
  question (status `needs review`, blank score), and never stores a key answer the teacher has not
  confirmed.
- Student IDs are strings everywhere (DB, CSV, matching): `"004217"` stays `"004217"`.
- One phone does everything; a printed quiz is locked (editing makes a copy); template ids are
  unique on the phone, allocated as `max(existing) + 1` in `0..62499`.
- Look (approved): colours Sheet White `#FBFBF8`, Graphite `#2E3236`, Ruled Blue `#3D6FB6`,
  Highlighter `#FFE14D`, Grading Red `#C0262D`, Pencil Grey `#8A9097` (non-text only: empty
  bubbles, icons), Pencil Text `#6A7077` (all secondary text; `#8A9097` fails 4.5:1 contrast),
  rule lines `#DCE3EC`.
  Type: Atkinson Hyperlegible Next only, tabular figures for scores and IDs. Lists are ruled rows,
  not cards. Highlighter marks only "to check" / "needs review". Red only for a failing score
  (< 50%). Sentence case; no all-caps labels; no `·` separators; no arrows on buttons.
- Copy: actions keep one name through the flow ("Save as CSV" → "Saved as CSV").
- Every screen works at 360 dp wide, has 48 dp touch targets, and passes Flutter's
  `meetsGuideline(textContrastGuideline)` and `androidTapTargetGuideline` in its widget test.

## Review Focus

1. A class-list CSV with leading-zero IDs, a header row, Windows line endings, or a duplicate ID →
   IDs kept as text, header skipped, duplicate reported, nothing silently dropped. (Task 5,
   `import_csv_test.dart`)
2. App killed mid-scan-session → every sheet scanned so far is still there on reopen. (Task 3,
   `persistence_test.dart`)
3. Same student scanned twice → "Replace or keep the first?" and exactly one result kept. (Task 6,
   `duplicate_student_test.dart`)
4. The engine refuses a photo (`ScanFailure`, e.g. "retake it") → its message is shown and nothing
   is saved. (Task 6, `scan_failure_test.dart`)
5. CSV saved while some students need review → their score cells are empty and status says
   `needs review`. (Task 6, `csv_export_test.dart`)

---

### Task 1: App skeleton, look, and shared widgets

**Files:**
- Create: `app/` via `flutter create --org org.bubblelibre --project-name bubblelibre --platforms android,ios app`
- Create: `app/lib/theme.dart`, `app/lib/widgets/bubble.dart`, `app/lib/widgets/highlight.dart`,
  `app/lib/widgets/ruled.dart`, `app/lib/widgets/tally.dart`
- Create: `app/assets/fonts/` (Atkinson Hyperlegible Next from the google/fonts repo,
  `ofl/atkinsonhyperlegiblenext`, plus its `OFL.txt`)
- Create: `app/test/widgets_golden_test.dart`, `app/test/offline_test.dart`
- Modify: `.github/workflows/` (new `app.yml`: `flutter test` on changes under `app/`)

**Interfaces:**
- Produces: `ThemeData bubbleLibreTheme()`; `enum BubbleState { empty, filled, faint }`;
  `Bubble({String? label, BubbleState state, double size = 34, VoidCallback? onTap})`;
  `Highlight({required Widget child})` (yellow marker swipe behind the child);
  `RuledList({required List<Widget> rows})`, `RuledRow({required Widget title, Widget? subtitle, Widget? trailing, VoidCallback? onTap})`;
  `Tally({required int done, required int total})` (row of small bubbles, wraps).

- [ ] **Step 1:** create the project, add the font assets in `pubspec.yaml`, delete the counter demo.
- [ ] **Step 2: Write failing tests:** golden tests `bubble_states.png` (empty/filled/faint with
  labels A–D), `ruled_rows.png` (three rows, one with `Highlight(Text('2 to check'))`),
  `tally.png` (12 of 20); `offline_test.dart` asserts the main `AndroidManifest.xml` does not
  contain `android.permission.INTERNET`. Load the bundled font in tests with `FontLoader` so
  goldens show real glyphs.
- [ ] **Step 3: Run** `flutter test` → FAIL.
- [ ] **Step 4: Implement** the theme and widgets; generate goldens with
  `flutter test --update-goldens`, then **look at every PNG** and compare against the approved
  mockup before accepting them.
- [ ] **Step 5: Run** `flutter test` and `flutter analyze` → clean.
- [ ] **Step 6: Commit** `feat(app): skeleton, grading-desk theme and shared widgets`

---

### Task 2: Template, layout and printable PDF in Dart

Port of `engine/bubblelibre/template.py` (`from_dict`, `_expand_block`, `validate`,
`marker_squares_mm`, `marker_ids`), `layout.py` (`layout_sheet`) and `render.py` (as PDF).
Parity with Python is the requirement; read the Python code fully first.

**Files:**
- Create: `engine/tools/export_app_fixtures.py` (writes `app/test/fixtures/*.json` and
  `app/assets/aruco_5x5_1000.json`)
- Create: `app/lib/sheet/template.dart`, `app/lib/sheet/layout.dart`, `app/lib/sheet/pdf.dart`
- Test: `app/test/sheet/template_parity_test.dart`, `app/test/sheet/layout_parity_test.dart`,
  `app/test/sheet/pdf_test.dart`, `engine/tests/test_app_pdf.py`

**Interfaces:**
- Produces: `Template.fromJson(Map<String, dynamic>)` (same template dict as Python, format 1);
  fields `id, name, widthMm, heightMm, bubbleDiameterMm, markerSizeMm, markerMarginMm,
  questions, nameBox`; `Map<int, List<Offset>> markerSquaresMm()`; `Map<int, int> markerIds()`;
  `Question { id, label, answerType, readRule, rowLabels, colLabels, List<List<Offset>> centers, required }`;
  `class TemplateError implements Exception`, `class LayoutError extends TemplateError`;
  `Map<String, dynamic> layoutSheet(Map<String, dynamic> spec)`;
  `Future<Uint8List> sheetPdf(Template t)` (A4/Letter page, vector bubbles, markers from the
  bundled ArUco bit table, bundled font).

**Fixture tool:** for the three `engine/sheets/*.json`, the spec example in the engine plan, and
`engine/templates/sample-quiz.json`, write `{spec?, template, expanded: [{id, centers}], markers}`;
plus the DICT_5X5_1000 bit matrices (`cv2.aruco` `bytesList` → 5×5 bits per id).

- [ ] **Step 1:** write and run the fixture tool.
- [ ] **Step 2: Write failing tests:** every fixture's `layoutSheet(spec)` equals its `template`
  (numbers within 1e-9); every `Template.fromJson(template)` question centre equals `expanded`
  within 1e-9; marker squares and ids equal; `layoutSheet` raises `LayoutError` for the same bad
  specs as `engine/tests/test_layout.py` (no id, id 70000, 400 six-option questions,
  `student_id_digits` 3 and 13). `pdf_test.dart` writes `build/test-sheet.pdf` for the 50-abcd
  layout. `engine/tests/test_app_pdf.py` (skipped when the file is missing): rasterise with
  `pdftoppm -r 200 -gray`, `scan` it with the Python engine → template id 1002, every response
  blank, no flags except the required blank Student ID.
- [ ] **Step 3: Run** both test suites → FAIL.
- [ ] **Step 4: Implement** the three Dart files.
- [ ] **Step 5: Run** `flutter test`, then `cd engine && .venv/bin/pytest tests/test_app_pdf.py -v` → PASS.
- [ ] **Step 6: Commit** `feat(app): template, layout and PDF sheets in Dart, at parity with the engine`

---

### Task 3: Storage and grading

**Files:**
- Create: `app/lib/data/db.dart` (drift tables + queries), `app/lib/data/grade.dart`
- Test: `app/test/data/persistence_test.dart`, `app/test/data/grade_parity_test.dart`
- Modify: `engine/tools/export_app_fixtures.py` (add grading fixtures)

**Interfaces:**
- Produces drift tables: `Quizzes(id int pk = template id, name, templateJson, keyJson?, printedAt?)`,
  `ClassLists(id, name)`, `Students(id, classListId, studentId text, name; unique(classListId, studentId))`,
  `Sheets(id, quizId, classListId, studentRowId?, responsesJson, flagsJson, resolvedJson, nameCrop blob?, createdAt)`.
  Full photos are never stored, only the name crop and flag crops (stricter than ADR-0006's
  delete-after-confirm). `AppDb.open(File)` and `AppDb.memory()`; `Future<int> nextTemplateId()`; `Future<Quiz> copyQuiz(int id)`.
- `grade.dart`: `({Map<String, dynamic> key, List<String> toFix}) keyFromScan(ScanOutcome o, Template t)`;
  `Grade grade(Map<String, Object?> responses, Map<String, dynamic> key, Set<String> flagged)` with
  `double? score`, `double maxScore`, `String status` (`ok` | `needs review`). Rules as in
  `engine/bubblelibre/grade.py`. (`ScanOutcome` comes from Task 4; until then, define it in
  `app/lib/engine/engine.dart` as specified there.)

- [ ] **Step 1: Write failing tests:** grading fixtures from Python (`score_question` cases of
  `engine/tests/test_engine.py::test_scoring_rules`, `test_unchecked_flag_blanks_score`,
  `test_record_only_flag_keeps_score`, `key_from_scan` on two saved scan outputs) match exactly;
  persistence: write a quiz and 3 sheets to a file DB, close, reopen → all there;
  `nextTemplateId` skips used ids; a printed quiz cannot be edited, `copyQuiz` gives a new id.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS, `flutter analyze` clean.
- [ ] **Step 5: Commit** `feat(app): local storage and grading at parity with the engine`

---

### Task 4: Engine boundary and stub

**Files:**
- Create: `app/lib/engine/engine.dart`, `app/lib/engine/stub_engine.dart`, `app/lib/engine/capture.dart`
- Modify: `engine/tools/export_app_fixtures.py` (scan outputs of 3 synthetic photos per sheet, with
  name crops and flag crops as PNG base64)
- Test: `app/test/engine/stub_engine_test.dart`

**Interfaces:**
- Produces: `abstract class Engine { Future<ScanOutcome> scan(Uint8List image, Template t); }`
  (throws `ScanFailure(String message)`);
  `ScanOutcome { Map<String, Object?> responses; List<Flag> flags; Uint8List? nameCropPng; Map<String, Uint8List> flagCropsPng }`;
  `Flag { questionId, reason, List<(int, int)> cells, Object? suggestion }` (reasons as in the
  glossary); `StubEngine(List<ScanOutcome Function()> script)` returns them in order, then throws
  `ScanFailure('no more stub sheets')`; `StubEngine.fromFixtures(String dir)`;
  `abstract class CaptureSource { Widget preview(); Future<Uint8List> capture(); }`,
  `CameraCaptureSource` (package `camera`, back camera, high resolution),
  `FakeCaptureSource` (returns a fixed byte list).
  shortcut: no auto-capture yet (needs marker detection from the phone engine); the scan screen has
  a shutter button. Upgrade in the phone engine plan.

- [ ] **Steps:** failing test (stub returns fixtures in order, then `ScanFailure`) → implement →
  pass → commit `feat(app): engine boundary, stub engine and capture source`

---

### Task 5: Making quizzes, printing, class lists

**Files:** `app/lib/screens/quizzes_screen.dart`, `new_quiz_screen.dart`, `sections_editor_screen.dart`,
`quiz_screen.dart`, `class_lists_screen.dart`, `class_list_screen.dart`, `app/lib/data/import_csv.dart`,
`app/lib/main.dart`; tests under `app/test/screens/` and `app/test/data/import_csv_test.dart`.

**Interfaces:**
- Consumes: Tasks 1–3. Produces `List<ImportedStudent> parseClassListCsv(String text)` with
  `ImportedStudent(studentId, name)` and `ImportProblems { duplicates, emptyRows }`.

Behaviour (spec steps 1–3 and 5):
- Quizzes (home): ruled rows (name; subtitle: question count and class or "not scanned yet";
  trailing `Highlight("N to check")` or the class average), "New quiz" button, an app-bar action
  "Class lists". Empty state: "No quizzes yet. Make one to print."
- New quiz: the three ready-made sheets from `engine/sheets/` (bundled as assets) and
  "Build your own". Build your own: name, paper (A4 default unless the phone region is US/CA/MX/PH,
  then Letter), Student ID digits 4–12 (default 6), a list of sections (type + count / digits /
  rows / items) with "Add section", and a live `SheetPreview` (CustomPaint of the template). A
  `LayoutError` is shown under the section that does not fit.
- Quiz screen: "Print" → `sheetPdf` → `Printing.layoutPdf`; printing sets `printedAt` and locks the
  quiz ("Edit a copy" offered instead of "Edit"). Answer key, Scan, Results entries (Task 6).
- Class lists: add/rename lists; a list screen with ruled rows of students, "Add student"
  (ID + name), "Import CSV" (`file_picker`). Import shows how many were added and lists problems.

- [ ] **Step 1: Write failing tests:** widget tests per screen with `AppDb.memory()`; golden
  `quizzes_screen.png` matching the approved home mockup; `import_csv_test.dart` covers Review
  Focus 1 (header row, `\r\n`, `004217`, duplicate, blank line, quoted name with a comma).
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** (use frontend-design for each screen; check
  goldens by eye against the mockup). **Step 4: Run** → PASS, analyze clean.
- [ ] **Step 5: Commit** `feat(app): quizzes, printing and class lists`

---

### Task 6: Answer key, scanning, checking, results, CSV

**Files:** `app/lib/screens/key_screen.dart`, `scan_screen.dart`, `check_screen.dart`,
`results_screen.dart`, `app/lib/data/export_csv.dart`; tests under `app/test/screens/` and
`app/test/data/csv_export_test.dart`.

Behaviour (spec steps 4, 6–9):
- Answer key: "Scan the answer sheet" (capture → `Engine.scan` → `keyFromScan`) or "Type it in".
  A ruled list of questions; questions in `toFix` are highlighted "? tap to fix"; tapping opens
  bubble choices drawn with `Bubble`. "Save key" is disabled until nothing is left to fix.
- Scan: pick a class list first. Camera preview fills the screen; shutter button; a bottom drawer
  with `Tally(done, total = class size)` and ruled rows (name, score or `Highlight("N to check")`).
  After each capture: `Engine.scan` → match `responses['student_id']` to the class list →
  save the sheet. Same student again → dialog "Replace or keep the first?". `ScanFailure` → show
  its message as a banner, save nothing.
- Check: one item at a time. Flag: the flag crop image, the reason in plain words ("C looks
  erased. Which did Ben mean?"), `Bubble` choices plus "Leave blank". Unmatched student: the name
  crop and a searchable list of the class's students. "Next (N left)".
- Results: title, subtitle with class, student count and average; ruled rows (name, ID in tabular
  figures, score; `Highlight("needs review")` instead of a score; red score when < 50%);
  "Save as CSV" → `share_plus`. CSV columns: `name, student_id, score, max_score, percent, status,`
  then one column per question (`q1, q2, …`; lists joined with `|`), scores blank while
  `needs review`.

- [ ] **Step 1: Write failing tests:** Review Focus 3, 4 and 5 tests; key screen blocks "Save key"
  while `toFix` is non-empty; goldens `scan_screen.png` (with `FakeCaptureSource` showing a grey
  placeholder), `check_screen.png`, `results_screen.png` matching the approved mockups.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** (frontend-design per screen; goldens checked
  by eye). **Step 4: Run** → PASS, analyze clean.
- [ ] **Step 5: Commit** `feat(app): answer key, scanning, checking, results and CSV`

---

### Task 7: Whole-flow test and docs

**Files:** `app/integration_test/flow_test.dart` (runs as a widget test with fakes),
`app/README.md`, `docs/adr/0002-python-reference-engine-then-cpp.md` (note: template, layout,
PDF and grading are ported to Dart with fixture parity; the scanner port is the next plan),
`GLOSSARY.md` (nothing new expected; add terms only if a screen introduced one).

- [ ] **Step 1: Write the flow test:** new quiz from "20 questions A–D" → print (fake printing) →
  type key → class list with 3 students → scan 3 stub sheets (one with a flag, one unmatched) →
  check both → results show 3 scores → CSV has 3 rows with the expected scores and `ok` status.
- [ ] **Step 2: Run** `flutter test integration_test/flow_test.dart` → PASS (fix forward through the
  owning task's files if it exposes a bug).
- [ ] **Step 3:** README (how to run, test, regenerate fixtures), ADR note. **Commit**
  `docs(app): whole-flow test, README, ADR-0002 note`
