# Typed answers and typed scores Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A teacher can give a student with no sheet a result, either by typing their answers or by typing a score. It shows as ✎ Typed everywhere and never hides a real sheet.

**Architecture:**
- A typed result is a row in `Sheets` with `typed = true` and no photo. Typed answers fill `responsesJson`; a typed score sets `typed_score` and leaves the answers empty.
- `SheetView` reads both, so grading, tries, retakes, the gradebook, exports and the backup work unchanged.
- One helper finds a student's typed result on a quiz. Every route that attaches a scanned sheet to a student uses it to ask which one to keep.

**Tech Stack:** Flutter, drift (schema 9 → 10), Riverpod; the existing bubble grid and the Excel and PDF writers.

**Spec:** `docs/superpowers/specs/2026-12-11-typed-scores-design.md`

## Global Constraints
- The label is `✎ Typed` everywhere a typed result shows.
- Reasons, all optional: `Lost sheet`, `Oral or make-up`, `Other`. Stored as `lost`, `oral`, `other`.
- Copy, exact:
  - keep-which question: `<First name> has a typed score (18/20).` or `<First name> has typed answers.`
  - its buttons: `Keep the scan`, `Keep the typed score` (or `Keep the typed answers`);
  - no key yet: `Set the answer key first`;
  - replacing a mark: `<First name> is marked Excused. Replace it with the typed score?` (or `typed answers`, or `Exempt`);
  - total lowered: `Typed score is above the new total`;
  - Excel note: `✎ Typed: <Last, First> (<quiz name>), …`.
- The typed score's step is the smallest item weight in the key; with every item worth 1, only whole numbers are allowed.
- Excel gradebook cells stay plain numbers. The CSV export gains a column `Typed` with `yes` or empty.
- A typed sheet: no photo and no name crop; `flagsJson '[]'`, `resolvedJson '{}'`; always has a student; cannot be moved.
- Scan counters ("N sheets scanned", `scannedStudents`) count scanned sheets only. Result states (Not scanned / Missed / score) count typed results.
- Logs carry no names, answers or IDs. Offline: no new dependency.

## Review Focus
1. **A scanned unmatched sheet whose ID reads as a student who has a typed result.** It must stay unmatched and never auto-attach. `_relinkSheets` (db.dart) already skips students who have a sheet on that quiz; pin it with a test in Task 2.
2. **The key changes after a typed score:**
   - out-of lowered below the score → To check with the copy above;
   - out-of raised → percent recomputed.

   Test in Task 1.
3. **A retake rule ("highest" or "latest") with a typed score as one of the tries.** The right try counts. Test in Task 1.
4. **A batch scan where two sheets read as the same student who has typed answers.** One question per sheet; the second asks about the first if the first was kept. Test in Task 2.
5. **A backup made before schema 10, restored after.** It migrates, and typed = false everywhere. Test in Task 1.

---

### Task 1: Data and grading

**Files:**
- Modify: `app/lib/data/db.dart` (Sheets columns, schema 10 migration, `addTypedSheet`, `updateTypedSheet`, `typedResultFor`)
- Modify: `app/lib/data/quiz_data.dart` (`SheetView`)
- Modify: `app/lib/data/stats.dart` (`itemAnalysis` skips answer-less sheets)
- Modify: `app/lib/data/tries.dart` (`scannedStudents` counts scanned sheets only)
- Test: `app/test/data/typed_sheets_test.dart` (new), plus the existing migration test

**Interfaces (produces):**
- `Sheets`: `BoolColumn typed` (default false), `RealColumn typedScore` (nullable), `TextColumn typedReason` (nullable).
- `Future<int> addTypedSheet({required int quizId, required int classListId, required int studentRowId, Map<String, Object?>? responses, double? score, String? reason})`. Exactly one of `responses` and `score` is given. It deletes an Excused or Exempt mark for that student on that quiz, in the same transaction.
- `Future<void> updateTypedSheet(int sheetId, {Map<String, Object?>? responses, double? score, String? reason})`
- `Future<SheetRow?> typedResultFor(int quizId, int studentRowId)`
- `SheetView`: `bool get typed`, `double? get typedScore`, `String? get typedReason`.
  - For a typed score, `score` is `typedScore` when it is no more than the key's max, else null and `typedOverTotal` is true.
  - `percent` uses the key's `maxScore`.
  - `toCheck` counts `typedOverTotal` as 1.
- `double typedScoreStep(Map<String, dynamic> key)`: the smallest item weight.

- [ ] **Step 1: Write failing tests** in `typed_sheets_test.dart`:
  - typed answers grade like a scan (same `score` as a scanned sheet with the same responses);
  - a typed score of 18 on a 20-point key → `score == 18`, `percent == 90`;
  - the key lowered to 15 → `score == null`, `toCheck == 1`, `typedOverTotal`;
  - `itemAnalysis` ignores a typed-score sheet but counts typed answers;
  - retake rule `'highest'` picks the typed 18 over a scanned 15, and `'latest'` picks the later one;
  - `scannedStudents` doesn't count typed sheets;
  - `addTypedSheet` removes an Excused mark;
  - `typedScoreStep` is 1 for an all-1-point key and 0.5 when one item weighs 0.5;
  - the migration from 9 keeps rows, with `typed == false`.
- [ ] **Step 2: Run them:** `flutter test test/data/typed_sheets_test.dart`. Expect compile errors.
- [ ] **Step 3: Implement.** Run `dart run build_runner build --delete-conflicting-outputs` for `db.g.dart`. Bump `schemaVersion` to 10 with `if (from < 10)` adding the three columns. `backupContents` accepts version 10.
- [ ] **Step 4:** Run the focused tests, then `flutter test` and `flutter analyze`.
- [ ] **Step 5: Commit** `feat(app): typed results are sheets with no photo: answers or a score, graded and counted like scans`

### Task 2: Never hide a real sheet

**Files:**
- Modify: `app/lib/screens/scan_flow.dart` (the already-scanned path, ~lines 90-110 and 403-500)
- Modify: `app/lib/widgets/scan_cards.dart` (the keep-which card)
- Modify: `app/lib/screens/check_screen.dart` (matching an unmatched sheet, ~line 130)
- Test: `app/test/screens/typed_keep_test.dart` (new), and a `_relinkSheets` test in `app/test/data/typed_sheets_test.dart`

**Interfaces:**
- Consumes: `typedResultFor` and `SheetView.typed`.
- Produces: `Future<bool?> askKeepWhich(BuildContext context, {required String firstName, required SheetRow typed})`, which returns true for keep the scan, false for keep the typed, and null on cancel.

- [ ] **Step 1: Write failing tests:**
  - a scan of a student with a typed score shows the card with the exact copy:
    - Keep the scan → the typed sheet is gone and the scan is saved;
    - Keep the typed → no new sheet;
  - matching an unmatched sheet to that student on the check screen asks the same question:
    - Keep the typed → the sheet stays unmatched;
  - a batch of two scans for the same student with typed answers → two questions;
  - `_relinkSheets` leaves an unmatched sheet unmatched when the student has a typed result on that quiz;
  - a typed sheet offers no Move action.
- [ ] **Step 2: Run them; expect them to fail.**
- [ ] **Step 3: Implement.** This replaces the already-scanned choice only when the existing sheet is typed. Scanned-on-scanned keeps today's flow.
- [ ] **Step 4:** Run the focused tests, then the full suite and analyze.
- [ ] **Step 5: Commit** `feat(app): a scan never silently replaces or hides a typed result: the teacher picks which to keep`

### Task 3: Typing answers and a score

**Files:**
- Modify: `app/lib/widgets/mark_sheet.dart` (adds `Type answers` and `Type a score` beside Mark excused and Mark exempt)
- Create: `app/lib/screens/type_answers_screen.dart` (every question on the check screen's bubble grid; Save)
- Create: `app/lib/widgets/type_score_sheet.dart` (number field `/ <max>`, step validation, reason chips, Save)
- Modify: `app/lib/screens/student_sheet_screen.dart` (for a typed sheet: `Edit answers` or `Change score`, plus `Delete`; no photo)
- Test: `app/test/screens/type_scores_test.dart` (new) and goldens `type_answers`, `type_score_sheet` (+`_dark`)

**Interfaces:**
- Consumes: `addTypedSheet`, `updateTypedSheet`, `typedScoreStep`, and the mark sheet's existing entry from Results (`results_screen.dart:472`) and the student report (`student_report_screen.dart:223`).

- [ ] **Step 1: Write failing tests:**
  - Type a score saves 18 with reason `oral`, and the Results row then reads `18/20 · 90% · Passed · ✎ Typed`;
  - with no key, Type a score shows `Set the answer key first` and saves nothing;
  - 18.5 on an all-1-point key is refused, with the field explaining whole numbers;
  - 21 on 20 is refused;
  - an Excused student asks the replace question first;
  - Type answers, with A–D tapped for every question, saves a typed sheet graded by the key; a blank question counts as blank;
  - Edit answers changes the score without adding a try;
  - Delete returns the student to Not scanned.
- [ ] **Step 2: Run them; expect them to fail.**
- [ ] **Step 3: Implement.** Reuse the check screen's grid widget; extract it into `app/lib/widgets/` if it is private to the screen. No photo panel for typed sheets.
- [ ] **Step 4:** Run the focused tests, regenerate and look at the new goldens (light and dark, and at 2x text if a large-text test covers these screens), then the full suite and analyze.
- [ ] **Step 5: Commit** `feat(app): Type answers and Type a score for a student with no sheet`

### Task 4: Showing ✎ Typed everywhere

**Files:**
- Modify: `app/lib/data/gradebook.dart` (`GradeCell` gains `bool typed`)
- Modify: `app/lib/data/gradebook_xlsx.dart` (the note under each tab)
- Modify: `app/lib/data/export_csv.dart` (the `Typed` column)
- Modify: `app/lib/data/backup_xlsx.dart` (readable tabs note; rewrite the "Excused and Exempt have no score" sentence only if it now misleads)
- Modify: `app/lib/data/report.dart`, `app/lib/sheet/report_card_pdf.dart` (`✎ Typed` and the reason)
- Modify: the Results, Students tab and student report screens' row and cell widgets (`✎ Typed` beside the score)
- Test: the existing `gradebook_test`, `gradebook_xlsx_test`, `csv_export_test` and report card tests gain typed cases; touched goldens regenerated

- [ ] **Step 1: Write failing tests:**
  - the gradebook cell for a typed 18 has `typed == true` and `score == 18`;
  - the xlsx cell is the number 18, and the tab's last rows contain `✎ Typed: Cruz, Ana (Quiz 3)`;
  - CSV row has `Typed` = `yes`, and a scanned row has it empty;
  - report card text contains `✎ Typed` and `Oral or make-up`;
  - the Results row semantics label includes `typed`.
- [ ] **Step 2: Run them; expect them to fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Run the focused tests, regenerate and look at the touched goldens, then the full suite and analyze.
- [ ] **Step 5: Commit** `feat(app): typed results say ✎ Typed in Results, the gradebook, Excel, CSV and the report card`

### Task 5: Wrap-up

- [ ] **Step 1:** CHANGELOG "Unreleased", under Added: `Type the answers or the score for a student with no sheet (lost paper, oral or make-up). It shows as ✎ Typed everywhere, and a later scan asks which to keep.`
- [ ] **Step 2:** Build a split-per-abi release with `--build-number=$(git rev-list --count HEAD)`, copying `key.properties` in and removing it after. Install it on the Realme. With the owner, type a score, type answers, then scan the same student, and check Results and the gradebook.
- [ ] **Step 3:** Publish the as-built canvas board. Open a website issue naming the new feature and the goldens touched. With the owner's OK, merge into `dev` and push.
