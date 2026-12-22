# Scan anywhere and foundations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Here each task runs as a supervised Orca worker; read the spec first.

**Goal:** Teachers can scan a mixed stack from anywhere with every sheet landing in the right quiz and class or the app asking; scores are hidden in lists, students can be edited and removed safely, class lists import from Excel, and the backup looks formal.

**Architecture:** A pure routing function decides where a sheet goes, and a small state holder (`ScanFlow`) turns its answer into one card at a time, so the screen only draws. The engine identifies the quiz among all templates. Removed students and moved sheets are marked by two new columns in one upgrade.

**Tech Stack:** Flutter, drift/SQLite (schema 5 to 6), Riverpod, opencv_dart, `archive` and `xml` for Excel files.

**Spec:** `docs/superpowers/specs/2026-11-06-scan-anywhere-design.md`, boards in `docs/superpowers/specs/2026-11-06-scan-anywhere/`, known gaps in `docs/superpowers/specs/2026-11-06-canvas-vs-app-differences.md`.

**Run:** from `app/`, `~/development/flutter/bin/flutter test <path>`. After any table change, `~/development/flutter/bin/dart run build_runner build --delete-conflicting-outputs`. Branch: `tumaobmaxjr/scan-anywhere`.

## Global Constraints

- No INTERNET permission and no network use. `test/offline_test.dart` must keep passing.
- Parity: the phone may flag or refuse more than the Python engine, never less. How a page is read doesn't change.
- 0 silent errors: never a score, a student match or a move on an uncertain reading.
- Upgrades keep all data, in one transaction. Deleted quiz IDs are never reused.
- Compare IDs with `studentWithId` and `studentIdKey`; IDs are text.
- Teacher copy is plain English with no technical terms. Exact wording comes from the boards and spec.
- Only `xml` may move from transitive to direct in `pubspec.yaml`. No other new package.
- Colours and spacing from the existing theme tokens. Every tap target at least 44px with a semantic label.
- Keep app-only warnings, empty states and tips (marked **E** in the differences list).

## Review Focus

1. A photo with the top of one sheet and the bottom of another, where the combined ID is a real quiz: must be refused, not scored as that third quiz. More quizzes on the phone make this likelier now that all are candidates. Test in Task 2.
2. A v5 database, or an old backup in either format, restored after the upgrade: everything is kept, no student removed, no sheet moved. Test in Task 1.
3. Excel IDs stored as numbers: 12 digits, `260107.0`, `1.04E+11` raw values, and text cells with spaces. Must give whole digits or a problem row, never a wrong ID. Test in Task 7.
4. A removed student's sheet scanned again: rule 6 Unknown ID, and Add to class brings the same student back with old scores and no duplicate row. Test in Task 3.
5. The same sheet still in view after an ask card is answered or closed, or after the app returns from the background: one card and no double save. Test in Task 4.

---

## Order and workers

| Task | Depends on | Builder | Reviewer |
|---|---|---|---|
| 0 Set up | none | coordinator | none |
| 1 Data | 0 | Sonnet | Opus |
| 2 Engine | 0 | Sonnet | Opus |
| 3 Routing | 1 | Sonnet | Opus |
| 4 Scan flow and cards | 2, 3 | Sonnet | Opus |
| 5 Navigation and hidden scores | 4 | Sonnet | Sonnet |
| 6 Edit class | 1 | Sonnet | Sonnet |
| 7 Excel import | 6 | Sonnet | Sonnet |
| 8 Backup | 1 | Sonnet | Sonnet |
| 9 Finish | all | Sonnet, coordinator for boards | Opus, whole branch |

Tasks 1 and 2 can run in parallel, and so can 5, 6 and 8. Remove each worker's workspace when its task is merged into the branch.

## Task 0: Set up (coordinator)

- [ ] Create the branch from master and commit the spec, boards and this plan.
- [ ] Download the current boards named in part 1 of the spec from the canvas into the boards folder: `Main`, `Settings`, `Scan`, `ScanProblems`, `Results`, `EditClass`, `Quiz`, `Students`, `StudentReportAna`, and refresh `ScanAsks`.

## Task 1: Data: removed students, moved sheets, new settings

**Files:** Modify `app/lib/data/db.dart`, `db.g.dart`, and each `studentsIn` caller found by grep. Test `app/test/data/persistence_test.dart`, `restore_test.dart`.

**Interfaces, produces:**
- `Students.removedAt`: nullable `DateTime`. `Sheets.movedFrom`: nullable text, `'quiz'` or `'class'`. `schemaVersion` 6.
- `Future<List<Student>> studentsIn(int classListId, {bool includeRemoved = false})`
- `Future<void> removeStudent(int id)` replaces `deleteStudent`. Sets `removedAt`; sheets stay linked.
- `Future<int> addStudent(...)` keeps its signature. A removed row with the same class and ID is restored with the new name and its ID returned.
- `Future<void> updateStudent(int id, {required String name, required String studentId})`. Throws `StudentIdTaken(String name, bool removed)` if another row in the class has that ID.
- `Future<void> setSheetClass(int sheetId, int classListId, {int? studentRowId})`
- `addSheet` gains `String? movedFrom`.
- Prefs keys: `show_scores_in_lists`, `backup_school`, `backup_teacher`.

Anything showing an existing sheet's student, such as `sheetViews`, reports and backup, must use `includeRemoved: true`.

- [ ] **Step 1: Write failing tests**

`upgrade_from_v5_keeps_everything`: open a v5 fixture; counts of classes, students and sheets are unchanged, `removedAt` and `movedFrom` are null. `restoring_old_backup_upgrades`: same through Restore, for `.xlsx` and `.sqlite`. `removed_student_keeps_sheets`: after `removeStudent`, `studentsIn` omits them, `studentsIn(includeRemoved: true)` has them, and the sheet's score is unchanged. `adding_same_id_restores`: same row ID, new name, `removedAt` null, one row. `update_to_taken_id_throws`: for a live and for a removed student, with `removed` set right. `delete_class_removes_all`: removed students go too.

- [ ] **Step 2: Run them and see them fail.** `flutter test test/data/persistence_test.dart test/data/restore_test.dart`
- [ ] **Step 3: Implement**, with the upgrade in one transaction like version 5's. Regenerate `db.g.dart`.
- [ ] **Step 4: Run all of `test/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `feat(app): removed students keep their scores, sheets can be marked as moved`

## Task 2: Engine finds the quiz among all templates

> **Notes after review (2026-11-06):** the mixed-sheet case cannot be caught from the image when the two sheets share a marker block, so it is closed at the source: `AppDb.nextTemplateId` picks a random unused id whose high and low value no live quiz has, deleted ids go in the pref `used_template_ids`, and a restore carries the used set, the frozen floor and the live ids over. Test `one_pose_mix_of_new_ids_refused`. Limit, tested as `one_pose_mix_of_old_consecutive_ids_known_limit`: quizzes made before this change stay exposed to each other, and with about 250 live quizzes any unused id is handed out. There is no `templatesById` provider (it went stale after an edit): Task 4 calls `allTemplates(db)` before each scan. See ADR-0001.

**Files:** Modify `app/lib/engine/engine.dart`, `stub_engine.dart`, `phone/phone_engine.dart`, `phone/pipeline.dart`, `scan_screen.dart` and `key_screen.dart` call sites. Add `Map<int, Template> templatesById` provider in `app/lib/data/quiz_data.dart`. Test `app/test/engine/photo_parity_test.dart`, `stub_engine_test.dart`.

**Interfaces, produces:**
- `Future<ScanOutcome> scan(Uint8List image, Map<int, Template> templates)`
- `ScanOutcome.templateId`: `int`.
- `class QuizNotOnPhone extends ScanFailure`, thrown for the "no known template" case only.
- `Future<Map<int, Template>> allTemplates(AppDb db)`, cached until a quiz changes.

The key screen passes only its own quiz's template, so a key sheet can't be another quiz. Scanner flows pass all.

- [ ] **Step 1: Write failing tests**

`finds_the_right_template_among_many`: a fixture photo with a map of 3 templates has that `templateId` and the same responses as today. `unknown_quiz_throws_QuizNotOnPhone`. `markers_disagreeing_still_refused`: existing cases unchanged. `mixed_sheet_photo_refused` (Review Focus 1): a photo built from the top half of quiz 101's sheet over the bottom half of quiz 102's, with a template map holding both, must throw `ScanFailure`.

- [ ] **Step 2: Run and see them fail.** If `mixed_sheet_photo_refused` fails on behaviour, add a check that the four markers fit the template's page shape within tolerance, and that the page content lines up across the join. Tune against all fixtures in `test/fixtures/photos` so none is newly refused. If it can't be made reliable, stop and report it to the coordinator.
- [ ] **Step 3: Implement.** Decode and identify first, then read with that one template, so the map isn't copied through more work than needed.
- [ ] **Step 4: Run `test/engine/`, including parity.** Expected: PASS with no parity fixture changed.
- [ ] **Step 5: Commit.** `feat(engine): identify the quiz among all templates`

## Task 3: Routing rules

**Files:** Create `app/lib/data/routing.dart`. Test `app/test/data/routing_test.dart`.

**Interfaces, consumes:** Task 1 student rows. **Produces:**

```dart
enum MovedFrom { quiz, klass }

sealed class SheetRoute {}
class SaveSheet extends SheetRoute { // classListId, Student? student, MovedFrom? moved
}
class AskWhichClass extends SheetRoute { // List<ClassList> options, for rule 4 and the fallback
}
class AskAddClass extends SheetRoute { // List<(ClassList, Student)> options, rule 5
}
class AskClassToAdd extends SheetRoute { // quiz has no classes: every class is an option
}

SheetRoute routeSheet({
  required int sheetQuizId,
  int? selectedQuizId,
  int? selectedClassId,
  String? readId, // null when missing or flagged unclear
  required List<ClassList> quizClasses,
  required List<ClassList> allClasses,
  required Map<int, List<Student>> activeStudents,
});

SaveSheet? fallbackClass(...) // same inputs: the fallback rule from the spec
```

- [ ] **Step 1: Write failing tests**, one per spec row, named `rule1_unclear_id_never_moves` through `rule6_id_nowhere_unmatched_in_fallback`, plus:
`rule2_student_on_two_lists_stays_in_selected`, `fallback_selected_class_when_it_uses_quiz`, `fallback_only_class`, `fallback_several_classes_asks`, `no_classes_asks_class_to_add`, each row of the moved table including `other_quiz_unmatched_is_moved` and `same_quiz_fallback_is_not_moved`, `from_home_never_moved`, and `removed_student_id_is_unknown` (Review Focus 4; the removed student isn't in `activeStudents`, so rule 6).
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement** as a pure function: no database and no Flutter imports beyond the data classes.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.** `feat(app): routing rules for where a scanned sheet goes`

## Task 4: Scan flow and cards

**Files:** Create `app/lib/screens/scan_flow.dart`, `app/lib/widgets/scan_cards.dart`, `app/lib/screens/moved_sheets_screen.dart`, `app/lib/widgets/pick_student_sheet.dart`. Modify `app/lib/screens/scan_screen.dart`, `results_screen.dart` (Moved here tag), `app/lib/feedback` code (new `ScanSignal.moved`). Test `app/test/screens/scan_flow_test.dart`, `scan_screen_test.dart`, `app/test/feedback_test.dart`.

**Interfaces, consumes:** `routeSheet`, `allTemplates`, Task 1. **Produces:**

```dart
sealed class ScanCard {}
// Saved, MovedQuiz, MovedClass, CheckQuestion, NoStudentId, UnknownId, AlreadyScanned,
// WhichClass, AddClass, ClassToAdd, CantRead, NotOnPhone, SavedNoKey

class ScanFlow extends ChangeNotifier {
  ScanFlow(AppDb db, {int? quizId, int? classId});
  ScanCard? get card;
  bool get waiting; // a card needs an answer; the camera doesn't capture
  List<int> get movedThisVisit; // sheet ids; a removed sheet drops out
  Future<void> handle(ScanOutcome outcome);
  void failed(ScanFailure e);
  Future<void> answer(Object choice); // the option picked on the card
  void setAside(); // the X: nothing saved, scanning resumes
  void removeMoved(int sheetId);
}
```

`ScanScreen.quizId` becomes `int?`; null is the any-quiz scanner from board `ScanAny`. Task 5 adds the button that opens it.

Boards: `ScanAny`, `ScanMovedQuiz`, `ScanMovedClass`, `ScanAsks`, `ScanProblems`, `MovedSheets`, `Scan`. Durations and signals are in the spec. The scanner card shows answers read, never a score (superseded 2026-12-22: [it shows the score](../specs/2026-12-22-quiz-form-and-scan-score-design.md)).

- [ ] **Step 1: Write failing tests** in `scan_flow_test.dart` with an in-memory database:
`moved_quiz_saved_and_listed`; `moved_class_saved`; `ask_card_saves_nothing_until_answered`; `setAside_saves_nothing`; `add_class_links_it_and_next_sheet_does_not_ask`; `leave_unmatched_chains_to_which_class`; `already_scanned_holds_new_sheet`; `keep_first_discards_new`; `replace_runs_on_destination`; `no_id_saved_before_card`; `unknown_id_add_to_class_restores_removed_student` (Review Focus 4); `pick_student_other_class_moves_without_marker`; `pick_student_runs_duplicate_check`; `same_sheet_in_view_after_answer_no_double_save` (Review Focus 5); `dispose_with_card_open_saves_nothing`; `count_not_changed_by_moved_sheet`; `cant_read_has_no_engine_words` (asserts no "marker" or "template" in any card text); `not_on_phone_message`; `removed_moved_sheet_drops_from_list`.
In `feedback_test.dart`: `moved_signal_differs_from_saved_and_check`, respecting the Settings switches.
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement `ScanFlow`, then the cards from the boards, then wire `scan_screen.dart`.** The screen keeps camera and gate handling, and draws `flow.card`. Scanning from inside a quiz still needs a class picked first; changing it applies to later sheets. Gate re-arm rules don't change.
- [ ] **Step 4: Run all of `test/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `feat(app): sheets go where they belong, the scanner asks when unsure`

## Task 5: Navigation and hidden scores

**Files:** Modify `home_shell.dart`, `quizzes_screen.dart`, `settings_screen.dart`, `quiz_screen.dart`, `results_screen.dart`, `class_list_screen.dart`. Test `test/screens/home_shell_test.dart` and each screen's test.

**Interfaces, consumes:** `ScanScreen` from Task 4 with `quizId` now optional, pref `show_scores_in_lists`. **Produces:** `showScoresProvider`.

- [ ] **Step 1: Write failing tests**

`bar_is_quizzes_scan_classes`; `scan_opens_any_quiz_scanner`; `scan_with_no_quizzes_says_make_one`; `gear_opens_settings_with_back`; `home_marked_row_shows_status_not_score`, also with the switch on; `quiz_class_row_shows_status`; `results_hides_scores_by_default`; `results_show_button_lasts_one_visit`; `results_class_numbers_stay_visible`; `class_list_no_average_when_off`; `class_list_average_when_on`; `switch_defaults_off_after_upgrade`; `exports_unchanged`.
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement** per the part 1 table and boards `Main`, `Settings`, `Results`, `ScanAny`.
- [ ] **Step 4: Run all of `test/`.** Golden images may change only for these screens; check before updating them.
- [ ] **Step 5: Commit.** `feat(app): scan from the bottom bar, scores hidden in lists`

## Task 6: Edit class and removing students

**Files:** Modify `new_class_screen.dart`, `class_list_screen.dart`, `results_screen.dart`. Create `app/lib/widgets/edit_student_sheet.dart`. Test `test/screens/new_class_screen_test.dart`, `class_list_screen_test.dart`.

**Interfaces, consumes:** Task 1.

- [ ] **Step 1: Write failing tests**

`edit_class_lists_students_with_search`; `edit_student_changes_name_and_id`; `edit_id_digits_only`; `edit_to_taken_id_shows_who`; `edit_to_removed_id_blocked_with_message`; `remove_warning_says_scores_kept`; `removed_tag_in_results`; `scanned_count_leaves_removed_out` (32 / 40); `delete_this_class_opens_sheet`.
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement** from board `EditClass`, including "Save changes". The class screen keeps its buttons and swipe.
- [ ] **Step 4: Run all of `test/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `feat(app): edit students, removing one keeps their scores`

## Task 7: Excel import

**Files:** Create `app/lib/data/read_xlsx.dart`, `app/lib/screens/import_guide_screen.dart`, `app/lib/screens/import_check_screen.dart`, and an asset-free template writer using `backup_xlsx.dart`'s sheet helpers. Modify `import_csv.dart`, `app_state.dart`, `new_class_screen.dart`, `class_list_screen.dart`, `class_lists_screen.dart`, `pubspec.yaml`. Test `test/data/read_xlsx_test.dart`, `import_csv_test.dart`, `test/screens/import_check_screen_test.dart`.

**Interfaces, produces:**
- `Map<String, List<List<String>>> readXlsx(Uint8List bytes)`: visible tab name to rows. Throws `ImportFileProblem(String message)` for damaged, password-protected, `.xls` or oversize files, using backup extraction's size limit.
- `int findHeadingRow(List<List<String>> rows)`; `ColumnGuess guessColumns(List<List<String>> rows, int headingRow)` with `idCol`, `nameCol`, `lastCol`, `firstCol`.
- `({List<ImportedStudent> students, ImportProblems problems}) parseClassList(rows, ColumnGuess cols, {required Set<String> removedIdKeys})`. `parseClassListCsv` calls it for CSV. Names from two columns are `Last, First`. `ImportedStudent` gains `returning`. `ImportProblems` gains `mixedIdLengths` and `longestId`.

- [ ] **Step 1: Write failing tests**

`reads_shared_and_inline_strings`; `skips_hidden_tabs_and_rows`; `formula_uses_cached_value`; `number_ids_whole_digits` (Review Focus 3: 12 digits, `260107.0` becomes `260107`, `1.04E+11` becomes `104000000000`); `id_with_fraction_is_a_problem`; `spaces_trimmed`; `title_rows_above_headings_found`; `surname_given_name_guessed`; `name_column_guessed`; `any_column_order`; `csv_still_works`, keeping all of the existing test file; `old_xls_message`; `password_protected_message`; `oversize_refused`; `damaged_file_message`; `nothing_saved_until_button`; `button_counts_returning`; `id_longer_than_default_warns` with spec wording; `mixed_id_lengths_warns`; `template_reads_back_empty_with_headings`.
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement** from boards `ImportGuide` and `ImportCheck`. Promote `xml` to a direct dependency at the version in the lockfile. Existing problem rules stay. Parse off the UI thread.
- [ ] **Step 4: Run all of `test/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `feat(app): import class lists from Excel, with a guide and a check`

## Task 8: Formal backup

**Files:** Modify `app/lib/data/backup_xlsx.dart`, `settings_screen.dart`. Create `app/lib/widgets/backup_sheet.dart`. Test `test/data/backup_xlsx_test.dart`, `test/screens/settings_screen_test.dart`.

**Interfaces, consumes:** prefs `backup_school`, `backup_teacher`, Task 1. **Produces:** `writeBackupXlsx(AppDb db, String path, {String? school, String? teacher})`.

- [ ] **Step 1: Write failing tests**

`each_tab_has_title_school_teacher_date`; `blank_school_and_teacher_allowed`; `heading_row_frozen_and_styled` (read the XML); `column_widths_set`; `score_columns_in_order`; `result_values` for Passed, Below pass mark, Not scanned and To check, using each quiz's pass mark; `to_check_and_no_key_show_no_score`; `row_per_student_per_list`; `unmatched_sheet_gets_a_row`; `removed_with_sheet_row_marked_Removed`; `removed_without_sheet_no_row`; `restore_still_works_and_unchanged`; `file_without_database_restore_message_changes_nothing`; `school_teacher_remembered`; `keep_as_is_warning_shown`; `sample_seed_tool_still_runs`.
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement** from boards `BackupSheet` and `BackupExcel`, with XML still built off the UI thread. Restore code doesn't change except its message if the test shows a gap.
- [ ] **Step 4: Run all of `test/`.** Expected: PASS.
- [ ] **Step 5: Commit.** `feat(app): formal Excel backup with school and teacher`

## Task 9: Finish

- [ ] **Step 1 (coordinator):** update the canvas: the app-only items kept (marked **E**), the Flow map, and part 1 changes. Copy changed boards into the spec folder.
- [ ] **Step 2:** extend `app/tool/seed_sample.dart` with a removed student, moved sheets, an unmatched sheet and a mixed class list case.
- [ ] **Step 3:** run `flutter analyze` and `flutter test`; expected clean and passing, with skips unchanged. Run the Python engine tests, which should be unchanged.
- [ ] **Step 4:** Opus reviews the whole branch against the spec.
- [ ] **Step 5:** build the APK with `GRADLE_OPTS=-Xmx3G flutter build apk --release --target-platform android-arm64` and confirm the manifest still has no INTERNET permission.
- [ ] **Step 6:** open a PR and give the owner the four hand checks from the spec. Don't merge until they say so.
