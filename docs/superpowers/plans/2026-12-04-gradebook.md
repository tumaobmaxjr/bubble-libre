# Gradebook export: implementation plan

> **For agentic workers:** each task runs as a supervised Orca worker (Sonnet builds, Opus reviews). REQUIRED
> SUB-SKILL: superpowers `subagent-driven-development` or `executing-plans`, with `test-driven-development`: write the
> failing test, see it fail, make it pass. Steps use `- [ ]`.

**Goal:** An "Export gradebook" Excel file — per class from the class screen, every class from Settings — with the
scores the app shows and never a number that is not final.

**Architecture:**
- The backup's xlsx writer moves to its own file and learns columns past Z, per-cell styles, frozen columns and set
  widths. The backup keeps using it, byte for byte the same sheets.
- A pure model (`ClassGradebook`) is built from `classReports`, the same rows the Students tab shows; a layout turns it
  into one tab per class. Nothing is stored.
- One sheet and one flow serve both entry points, sharing through `shareExportFile` as the CSV and PDF do.

**Tech Stack:** Flutter, drift/SQLite, Riverpod, `archive` (already a dependency).

**Spec:** `docs/superpowers/specs/2026-12-04-gradebook-design.md` (decisions, copy, edge cases, owner's questions) and
its boards in `docs/superpowers/specs/2026-12-04-gradebook/`. Executors read both.

**Run:** from `app/`, `~/development/flutter/bin/flutter test <path>`. Export first:
`PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=~/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`.
One flutter process at a time. Branch: `gradebook`.

## Global Constraints

- Offline, no INTERNET permission. **No new runtime package**: the xlsx writer exists (`archive`).
- Leave `engine/`, `app/lib/engine/` and `app/lib/sheet/` untouched.
- `app/pubspec.yaml` keeps `parallel_jobs: 2` for the OpenCV build; one flutter process at a time.
- **0 silent errors:** a cell is a number only when the app shows that number as final (spec §5). A `To check` or
  `No key yet` cell makes that student's Average and Result `To check`.
- The backup file's tabs do not change (its tests pass unchanged).
- Copy exactly from the spec's copy table. Plain English.
- Tap targets at least 48. Light and dark: every new element checked in both. No new app colour: `Palette` only.
- The export never touches `last_backup_at` or the Home backup card.

## Review Focus

1. **A cell to check never leaks a number:** a student with one `To check` or `No key yet` cell has `To check` in
   Average and Result, also when their other quizzes are all final, and also on a retake under Highest try where the
   later try waits. (Task 2 tests `open cell blocks the average`, `retake try to check`.)
2. **The file agrees with the app:** for the same fixture, each score/word equals the Students tab's cell, and `Done`
   in Status equals `ClassQuizSummary.done` on the dashboard. (Task 2 test `matches the dashboard`.)
3. **Excel opens every file:** 30+ columns, `&` and `<` in a class name, two classes with the same name, a class name
   of 40 characters, a name of only `[]:*?/\`. (Task 1 and Task 3 tests, with openpyxl when present.)
4. **IDs and names stay text:** `004217` and a 12-digit LRN keep every digit; a name starting with `=` is text. (Task 3
   test `ids stay text`.)
5. **Nothing is claimed that did not happen:** a dismissed share says nothing; an error says
   `Could not make the gradebook. Try again.`; neither touches backup prefs; a second tap while one runs does nothing.
   (Task 4 tests.)

---

### Task 1: The xlsx writer, shared (Sonnet)

**Files:**
- Create: `app/lib/data/xlsx_writer.dart` (moved from `backup_xlsx.dart`: `_styles`, `_cellText`, `_sheetXml`,
  `_parts` minus the backup part, `_months`)
- Modify: `app/lib/data/backup_xlsx.dart` (uses the writer; keeps its rows, Read me, database part and restore code)
- Test: `app/test/data/xlsx_writer_test.dart`; `app/test/data/backup_xlsx_test.dart` unchanged and green

**Interfaces — Produces:**
- `class XlsxTab { XlsxTab(this.rows, {this.head, this.percent, this.freezeCols = 0, this.widths, this.headHeight}); final List<List<Object?>> rows; final int? head, percent; final int freezeCols; final List<double>? widths; final double? headHeight; }`
  — `head`/`percent` keep the backup's meaning; `widths` (characters) replace the measured widths when given;
  `headHeight` (points) sets the header row's height.
- `class XCell { const XCell(this.value, this.style); final Object? value; final int style; }` — a cell whose style the
  caller chooses; the backup's guessing (red/grey words, banding) applies only to bare values.
- Style indices (`const`): existing 1–12 unchanged; new `xYellow = 13` (bold, `#FFE14D` fill: To check, No key yet),
  `xRedPercent = 14` / `15` (red bold, `0"%"`; plain / banded), `xMissedZero = 16` / `17` (red bold, format
  `0;-0;"0 · Missed"`), `xGreyWord = 18` / `19` (grey, `shrinkToFit`), `xHeadWrap = 20` (heading, right, wrap).
- `String columnName(int index)` — 0 → `A`, 25 → `Z`, 26 → `AA`, 701 → `ZZ`, 702 → `AAA`.
- `String sheetXml(XlsxTab tab)`
- `Map<String, String> workbookParts(Map<String, XlsxTab> tabs, {bool readOnly = false, String extraTypes = '', String extraRootRels = ''})`
  — tab names XML-escaped; the backup passes `readOnly: true` and its part's type and relation.
- `String monthName(int month)` (from `_months`).

- [ ] **Step 1: Failing tests** in `xlsx_writer_test.dart`:
  - `columnName`: `[0, 25, 26, 51, 701, 702].map(columnName)` equals `['A', 'Z', 'AA', 'AZ', 'ZZ', 'AAA']`.
  - `30 columns round-trip`: a tab with one row of 30 strings `c0`…`c29`, zipped from `workbookParts`, read back with
    `readXlsx` (`app/lib/data/read_xlsx.dart`): the row equals the input; the XML holds `r="AD1"`.
  - `XCell keeps its style`: `sheetXml(XlsxTab([[XCell(0, xMissedZero)]], head: null))` contains `s="16"` and `<v>0</v>`.
  - `frozen columns`: `XlsxTab(rows, head: 2, freezeCols: 3)` writes `xSplit="3"`, `ySplit="3"`, `topLeftCell="D4"`.
  - `widths`: `widths: [15, 12]` writes `width="15"` for column 1 and `width="12"` for column 2.
  - `tab name escaped`: `workbookParts({'A & <B>': tab})['xl/workbook.xml']` contains `name="A &amp; &lt;B&gt;"`.
  - `readOnly only when asked`: default parts have no `fileSharing`.
  - `opens in openpyxl` (skip without it, as `backup_xlsx_test.dart` does): a 30-column tab with every new style loads.
- [ ] **Step 2:** Run `flutter test test/data/xlsx_writer_test.dart` → fails (no file).
- [ ] **Step 3:** Move the writer; replace `String.fromCharCode(65 + c)` with `columnName(c)`; add the new
  styles to `styles.xml` (update `cellXfs count`, `numFmts`, `fonts`, `fills` counts); `sheetXml` writes `xSplit`
  and `topLeftCell` from `freezeCols`, `<row ht=… customHeight="1">` for `headHeight`.
- [ ] **Step 4:** `flutter test test/data/xlsx_writer_test.dart test/data/backup_xlsx_test.dart test/data/restore_test.dart` → all pass, backup tests untouched.
- [ ] **Step 5:** Commit `refactor(app): the xlsx writer is shared, and handles columns past Z`.

### Task 2: The gradebook model (Sonnet)

**Files:**
- Create: `app/lib/data/gradebook.dart`
- Test: `app/test/data/gradebook_test.dart`

**Interfaces:**
- Consumes: `classReports(db, id, includeRemoved: true, onBad:)`, `ReportRow` (`countsAsZero`, `notOnList`,
  `asPercent`, `right`, `total`, `percent`), `shownPercent`, `fmtNum`, `byLastName`, `lastFirst`, `keyOf`,
  `maxScoreOf`, `db.sheetsOfClass`, `db.quizzesOfClass`, `db.allClassLists`.
- Produces:
  - `enum GradeKind { score, missedZero, notScanned, notOnList, excused, exempt, toCheck, noKey, retakeOtherLength, empty }`
  - `typedef GradeCell = ({GradeKind kind, num? score, num? percent, bool below, String? text})` — `score`/`percent`
    as shown (`fmtNum`, `shownPercent`); `text` only for `retakeOtherLength` (`'17/25 retake'`).
  - `class GradebookColumn { final Quiz quiz; final DateTime? date; final num? outOf; final int passPercent; final String? retakeRule /* null: no retake quiz */; final String status; }`
    — `status` ∈ `Done`, `In progress`, `{n} to check`, `No key yet` (spec §3).
  - `class GradebookRow { final String last, first, studentId; final List<GradeCell> cells; final num? average; final String result; final bool removed; }`
    — `result` ∈ `Passed`, `Below`, `To check`, `No scores yet`; `average` null unless a number shows.
  - `class ClassGradebook { final ClassList list; final List<GradebookColumn> columns; final List<GradebookRow> rows /* on the list, then removed */; final String? averageMark /* '75%' or "Each quiz's" */; final List<String> notTaken; final int unreadable; final Map<String, int> toCheck, notMatched; final List<String> noKey; }`
    (the three maps/lists keyed by quiz name, in column order)
  - `Future<ClassGradebook> classGradebook(AppDb db, int classListId)`
  - `Future<List<ClassGradebook>> gradebooks(AppDb db, {int? classListId})` — one class, or every class by name.
  - `({int toCheck, List<String> toCheckQuizzes, List<String> noKey, bool noColumns}) openCells(List<ClassGradebook> books)`
    — for the confirm sheet's note.

- [ ] **Step 1: Failing tests** (build the fixture as `missed_zero_test.dart` and `tries_reports_test.dart` do: real
  `AppDb` on a temp file, `createQuiz`, `setKey`, `addSheet`, marks). One fixture mirrors the `GradebookExcel` board:
  Grade 8 Rizal, Math Quiz 1 (Oct 24, 20 items), Math Quiz 2 (Nov 4, 20, retake quiz, highest), Math Quiz 3 (Nov 18,
  25, one sheet with an open flag), students as on the board, Villanueva removed after Quiz 1.
  - `board fixture`: Aquino cells scores `[18, 16, 21]`, percents `[90, 80, 84]`, average `85`, `Passed`; Bautista
    Quiz 2 `score == 17` (the retake), average `73`, `Below`; Dela Cruz Quiz 2 `kind == missedZero`, `score == 0`;
    Garcia Quiz 1 `exempt`; Santos Quiz 1 and 2 `notOnList`, average `88`; Cruz Quiz 1 `excused`, Quiz 3 `toCheck`,
    `average == null`, `result == 'To check'`; Villanueva `removed`, Quiz 2 and 3 `empty`, average `70`.
  - `columns`: 3 columns (the retake quiz has none), Status `['Done', 'Done', '1 to check']`, Quiz 2
    `retakeRule == 'highest'`, `averageMark == '75%'`.
  - `open cell blocks the average`: one student, three Passed quizzes and one `No key yet` → `average == null`,
    `result == 'To check'`.
  - `retake try to check`: highest rule, first try 18/20 settled, retake try with a flag → cell `toCheck`, no average.
  - `retake of another length`: counted try on a 25-item retake of a 20-item quiz → `retakeOtherLength`,
    `text == '17/25 retake'`, `percent == 68`.
  - `just under the mark`: 74.6% under 75 → percent `74`, `below == true`.
  - `not Done stays Not scanned`: no newer quiz, one student with no sheet → `notScanned`, Status `In progress`, the
    student's average leaves it out.
  - `different pass marks`: marks 70 and 80 → `averageMark == "Each quiz's"`; a student at 76 average → `Passed`
    (mean mark 75); at 74 → `Below`.
  - `quiz not taken`: a quiz on the class with no sheet or mark → not a column, `notTaken == ['Quiz 4']`.
  - `no quiz`: a class with students and no quiz → `columns` empty, rows have empty `cells`, `result == 'No scores yet'`.
  - `unmatched sheet`: an unmatched sheet on Quiz 1 → `notMatched == {'Math Quiz 1': 1}`; students it may belong to are
    `toCheck`.
  - `matches the dashboard`: for the board fixture, each column's Status is `Done` exactly when
    `loadDashboard(db, id)`'s entry has `summary.done(newerQuizExists: newerExists)` (test-only import).
  - `openCells`: over the board fixture → `toCheck == 1`, `toCheckQuizzes == ['Math Quiz 3']`, `noKey` empty.
- [ ] **Step 2:** Run `flutter test test/data/gradebook_test.dart` → fails.
- [ ] **Step 3:** Implement in `gradebook.dart`. Map each `ReportRow` by `quiz.id` (a removed student's rows skip
  quizzes without a sheet: those cells are `empty`). The average is the mean of the cells' unrounded percents
  (`ReportRow.percent`), shown with `shownPercent(mean, mark)`; `mark` is the shared pass mark, else the rounded mean of
  the marks of the quizzes in that student's average. Status follows spec §3. Unreadable quizzes come from `onBad`
  (`q…` ids), as the backup counts them.
- [ ] **Step 4:** Run the test → pass. Run `test/data/report_test.dart test/data/missed_zero_test.dart` → still pass.
- [ ] **Step 5:** Commit `feat(app): the gradebook model, from the rows the Students tab shows`.

### Task 3: The gradebook file (Sonnet)

**Files:**
- Create: `app/lib/data/gradebook_xlsx.dart`
- Test: `app/test/data/gradebook_xlsx_test.dart`

**Interfaces:**
- Consumes: Task 1 (`XlsxTab`, `XCell`, style constants, `workbookParts`, `monthName`), Task 2 (`ClassGradebook`).
- Produces:
  - `Future<List<int>> gradebookXlsx(List<ClassGradebook> books, {String? school, String? teacher, required DateTime now})`
    — zips in `Isolate.run`, returns the bytes.
  - `List<String> tabNames(List<String> classNames)` — spec §6.
  - `String gradebookFileName(String? className, DateTime now)` — `'Grade 8 Rizal gradebook 2026-12-04.xlsx'`;
    null → `'All classes gradebook 2026-12-04.xlsx'`.

- [ ] **Step 1: Failing tests** (read back with `readXlsx`; the board fixture from Task 2 can be built in a shared
  helper `test/data/gradebook_fixture.dart`):
  - `layout`: row 1 `['Grade 8 Rizal']`; rows 2–5 labels `School`, `Teacher`, `Exported on`, `Notes`, with
    `December 4, 2026` and the legend sentence from the spec; row 6 `To check` with
    `1 score on Math Quiz 3 is still to check. Check it in the app, then export again for final grades.`; info rows
    `Quiz date`, `Out of`, `Pass mark`, `Retake`, `Status`; the header row
    `['Last name', 'First name', 'Student ID', 'Math Quiz 1', 'Math Quiz 2', 'Math Quiz 3', 'Math Quiz 1 %', 'Math Quiz 2 %', 'Math Quiz 3 %', 'Average', 'Result']`.
  - `cells`: Dela Cruz's Quiz 2 cell is `<v>0</v>` with `s="16"`; Cruz's Quiz 3 cells and Average are `To check` with
    `s="13"`; Santos' Quiz 1 is `Not on the list yet` with style 18 or 19.
  - `no Retake row without retakes`: a fixture with no retake quiz has no row starting `Retake`.
  - `removed section`: after one empty row, `Removed from the class: only quizzes with their sheet are shown`, then
    Villanueva.
  - `ids stay text`: IDs `004217` and `136512090014`, a name `=HYPERLINK("x")` → read back exactly, as text cells.
  - `frozen and sized`: the sheet XML has `xSplit="3"` and the header row's `ySplit`; column C width 15.
  - `tabNames`: `['Grade 8', 'grade 8', 'History', '[]:*?/\\', 'A' * 40]` →
    `['Grade 8', 'grade 8 (2)', 'History (2)', 'Class', 'A' * 31]`; a 31-character duplicate → 27 characters + ` (2)`.
  - `file name`: `gradebookFileName('7/A: "Narra"', DateTime(2026, 12, 4)) == '7-A- -Narra- gradebook 2026-12-04.xlsx'`.
  - `no quiz class`: header `['Last name', 'First name', 'Student ID']` and row 6 `No quiz has sheets from this class yet.`
  - `not taken and unreadable lines`: `Left out` lines as in spec §3.
  - `opens in openpyxl` (skip without it), and with LibreOffice when present, as the backup test does: a two-tab file
    with 14 quizzes (32 columns).
- [ ] **Step 2:** Run `flutter test test/data/gradebook_xlsx_test.dart` → fails.
- [ ] **Step 3:** Implement. Widths per spec §3 (A/B from the longest name, clamped 12–30). Header height 30 points.
  Banding: odd data rows use the banded variant of each style.
- [ ] **Step 4:** Run → pass.
- [ ] **Step 5:** Commit `feat(app): the gradebook workbook, one tab per class`.

### Task 4: Sheet, flow and entry points (Sonnet)

**Boards:** `ClassGradebook(Dark)`, `SettingsGradebook(Dark)`, `GradebookSheet(Dark)`.

**Files:**
- Create: `app/lib/widgets/gradebook_sheet.dart` (`GradebookSheet` widget, `exportGradebook` flow)
- Modify: `app/lib/app_state.dart` (`shareGradebookProvider`), `app/lib/screens/class_list_screen.dart` (app bar
  button), `app/lib/screens/settings_screen.dart` (first row of Your data)
- Test: `app/test/screens/gradebook_export_test.dart`; goldens `gradebook_sheet(_dark).png`, updated
  `settings_screen(_dark).png` and `class_students(_dark).png`

**Interfaces:**
- Consumes: Task 2 `gradebooks`, `openCells`; Task 3 `gradebookXlsx`, `gradebookFileName`; `runExclusive`,
  `withProgress`, `FieldWithLabel`, `SheetHandle` from `backup_sheet.dart`; `shareExportFile`.
- Produces:
  - `final shareGradebookProvider = Provider<Future<ShareResultStatus> Function(List<int> xlsx, String fileName)>` — as
    `sharePdfProvider`, with MIME `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`.
  - `Future<void> exportGradebook(BuildContext context, WidgetRef ref, {int? classListId})` — null: every class.
  - `class GradebookSheet extends StatefulWidget { const GradebookSheet({required this.eyebrow, required this.allClasses, this.note, this.softNote, this.school = '', this.teacher = ''}); }`
  - `String? gradebookNote(({int toCheck, List<String> toCheckQuizzes, List<String> noKey, bool noColumns}) open)` —
    the sheet's yellow note text, or null (spec §2).

- [ ] **Step 1: Failing tests:**
  - `gradebookNote`: `(toCheck: 1, toCheckQuizzes: ['Math Quiz 3'], noKey: [], noColumns: false)` →
    `'1 score is still to check on Math Quiz 3. Those cells say To check or No key yet, not a number, and those students have no average yet. Check them first if you need final grades.'`;
    with `noKey: ['Quiz 4']` too, both sentences; all zero → null.
  - `class action shares one file`: on the class screen, tap `Export gradebook` (by tooltip), `Share file` → the fake
    share gets one file named `Grade 8 Rizal gradebook {today}.xlsx` that `readXlsx` reads; snack `Gradebook shared`.
  - `dismissed says nothing; unavailable says Sent to the share menu`.
  - `error`: a share that throws → snack `Could not make the gradebook. Try again.`; `last_backup_at` unchanged.
  - `second tap does nothing`: two taps while the first runs → one share.
  - `no students, no button`: an empty class shows no `Export gradebook` tooltip.
  - `Settings row`: with two classes, the row shares `All classes gradebook {today}.xlsx` with two tabs; with no classes
    the row is off and reads `Export gradebook, no classes yet`.
  - `school and teacher saved`: typed values reach `backup_school` / `backup_teacher` and rows 2–3 of the file.
  - `tap targets`: the app bar button and both sheet buttons are at least 48 × 48 (`meetsGuideline(androidTapTargetGuideline)`).
  - Goldens, light and dark: the sheet with the to-check note; Settings; the class screen.
- [ ] **Step 2:** Run `flutter test test/screens/gradebook_export_test.dart` → fails.
- [ ] **Step 3:** Implement as the boards: the flow loads `gradebooks` before the sheet (to fill eyebrow and note),
  then `withProgress('Making the gradebook…')`, `gradebookXlsx`, the share provider. Snack copy from the spec. The
  class screen button sits left of Edit class and is hidden while `reports.isEmpty`.
- [ ] **Step 4:** Run the new test, `test/screens/settings_screen_test.dart`, `test/screens/class_dashboard_test.dart`
  → pass. Regenerate the three changed goldens with `--update-goldens`, then look at each image.
- [ ] **Step 5:** Commit `feat(app): export the gradebook from a class and from Settings`.

### Task 5: Finish

- [ ] Opus reviews the whole branch against the boards and the Review Focus; fix what it finds.
- [ ] Full `flutter analyze` and `flutter test` (one process).
- [ ] Open the board-fixture file in LibreOffice (or Excel on the owner's machine) and compare with `GradebookExcel`.
- [ ] Website: a new feature users see (a class screen button, a Settings row, a new file). With the owner's OK, open an
  issue in `tumaobmaxjr/bubblelibre-website` naming it and the goldens touched (`settings_screen`, `class_students`,
  `gradebook_sheet`), for `sync-with-app`.
- [ ] Build the APK and install it on the Realme; the owner exports one class and all classes, opens both in Excel or
  Google Sheets, and pastes a score block into a school form.
- [ ] Open a PR. Don't merge until the owner says so.
