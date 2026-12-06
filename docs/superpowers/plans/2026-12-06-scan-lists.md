# Scan and lists: implementation plan

> **For agentic workers:** four tasks, one Sonnet builder each, as supervised Orca workers, then an Opus review.
> Steps use `- [ ]`. Work test first (superpowers `test-driven-development`): write the failing test, see it fail,
> then make it pass.

**Goal:**
- The shutter says when it helps.
- A saved sheet visibly flies into the count.
- Classes and Home open with the most recently changed first, and can sort by name (and date on Home).
- An opened sheet can be removed in one step.

**Spec:** `docs/superpowers/specs/2026-12-06-scan-lists-design.md`. The § numbers below refer to it. Copy §3 exactly.
The boards are in `docs/superpowers/specs/2026-12-06-scan-lists/`: `ScanShutter`, `SavedAnimation`, `ListOrder` and
`RemoveSheet`, each with a `…Dark` twin.

**Run:** from `app/`, run `~/development/flutter/bin/flutter test <path>`. Always export these first:
`PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=~/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`.
Regenerate drift code with `dart run build_runner build --delete-conflicting-outputs` (Task 3 only).

**Branch:** `scan-lists`, based on `camera-denied` (PR #18). Each task is its own commit on it.
- Tasks 1, 2 and 4 are independent. Task 1 and Task 2 both edit `camera_pane.dart`, so run them one after the other.
- Task 3 is independent of all three.

## Global Constraints

- **Offline.** `AndroidManifest.xml` is unchanged. `offline_test.dart` passes unchanged. No new package.
- **0 silent errors.** Every `catch` shows a line, or is decoration documented in the spec (the flight's missing
  photo, §2.2).
- **English, plain words.** Targets are 48 dp. Every button has a TalkBack label.
- **Camera colours only** inside the pane. Every existing golden stays unchanged, except those a task names.
- **Website:** these change what users see. After merge, the coordinator opens an issue in
  `tumaobmaxjr/bubblelibre-website` naming the four changes and the goldens below. Builders don't post to GitHub.

## Task 1: the shutter's role (`ScanShutter`, §2.1)

**Files:**
- `app/lib/engine/phone/capture_gate.dart`
- `app/lib/widgets/camera_pane.dart`
- `app/test/engine/capture_gate_test.dart`
- `app/test/screens/scan_screen_test.dart`
- `app/test/screens/camera_off_test.dart`
- `app/test/screens/scan_stuck_golden_test.dart` (new)

- [ ] **Test first, the gate.** Add these tests to `capture_gate_test.dart`, using its existing `FrameInfo` helpers:
  - 10 armed frames with four squares and `sharpness` 100 give `hint == CaptureGate.stuck`. 9 frames give
    `'Hold still'`.
  - The same holds for 10 frames whose squares move more than `maxMoveFraction`.
  - Frame 6 with three squares resets the count, so frame 15 is still not stuck.
  - After a fire, the post-fire frames never give `stuck`.
  - `reset(armed: false)` and `reset(armed: true)` clear the count.
  - A doubled marker (cut first) never gives `stuck`.
- [ ] **Make it pass.**
  - Add `static const stuck = "Too dark or blurry. Tap the button to take it.";`
    and `static const stuckFrames = 10;`.
  - In `feed`, count armed frames whose `_feed` left `hint == 'Hold still'`, and reset the count on any other hint.
    At `stuckFrames` or more, set `hint = stuck`.
  - `reset` sets the count to 0.
  - Don't touch `taken` or `ready`.
- [ ] **Test first, the pane.**
  - A `FakeCaptureSource(hints: Stream.value(CaptureGate.stuck))` shows the stuck text and a down arrow glyph. The
    pill is a live region.
  - The shutter's semantics label is "Take the photo now". Update `camera_off_test.dart`'s "Scan sheet, disabled"
    expectation to "Take the photo now".
  - `expectGuidelines` passes.
- [ ] **Make it pass** in `_HintPill`:
  - With `text == CaptureGate.stuck`, draw the dark pill with `BoardIcons.arrowDown(size: 18, stroke: 2.2)` and wrap
    it in `Semantics(container: true, liveRegion: true)`.
  - Add `const _HintPill(CaptureGate.stuck)` to the hint-size `IndexedStack`, so the guide sits above the tallest
    pill.
  - Change the shutter's `Tooltip.message` to `'Take the photo now'`.
- [ ] **Goldens:** `scan_stuck` (390 × 672) and `scan_stuck_big_text` (`textScale` 2). Compare each with the
  `ScanShutter` board's frame 2. Run every camera golden. Only the 2 new files may change.
- [ ] Run `flutter test test/engine test/screens`, then commit:
  `feat(app): the gate says when the shutter helps; the shutter says what it does (scan-lists Task 1)`.

## Task 2: the saved flight (`SavedAnimation`, §2.2)

**Files:**
- `app/lib/screens/scan_flow.dart`: `Saved` gains `photo`
- `app/lib/widgets/saved_flight.dart` (new)
- `app/lib/widgets/camera_pane.dart`: a `flight` slot
- `app/lib/screens/scan_screen.dart`
- `app/test/screens/saved_flight_test.dart` (new)
- `app/test/screens/saved_flight_golden_test.dart` (new)

- [ ] **Test first, the card carries the photo.** In `scan_flow_test.dart`, a clean scan's `Saved` card has
  `photo == outcome.photoWebp`. Pass the bytes from `handle` through `_showFor` into `Saved(…, photo:)`. Don't read
  them back from the database.
- [ ] **Test first, the flight** (`saved_flight_test.dart`, with `scan_helpers.dart`'s harness):
  - A clean sheet finds `Key('saved-flight')` at 0 ms. It is gone after `pump(700 ms)`.
  - A `CheckQuestion`, `NoStudentId` or `MovedQuiz` sheet finds no flight.
  - A clean sheet, then a `NoStudentId` card 300 ms later: the flight is gone at once, and the card is fully visible
    (`tester.getRect` of the card doesn't intersect the flight).
  - With `MediaQueryData(disableAnimations: true)`: no `Image` inside the flight, and `Key('saved-tick')` is inside
    the counter. It is gone after 1.5 s.
  - **It doesn't slow scanning:** a fake with 2 auto photos reads the 2nd before 650 ms have passed after the 1st's
    `Saved`. Check the `retakes` length, or the 2nd sheet's card.
  - The flight is excluded from semantics. The `Saved` card is still the live region.
  - With `photo: null`, the check disc flies and no error is thrown.
- [ ] **Make it pass.**
  - `SavedFlight` is a `StatefulWidget` with one `AnimationController(650 ms)`. It takes `photo`, `from` (the
    guide's rect) and `to` (the counter number's rect). The intervals are those of §2.2's table.
  - The image is `Image.memory(photo, cacheWidth: 360, gaplessPlayback: true, errorBuilder: → SizedBox.shrink())`.
    It sits in a white 2 dp, radius 8 frame, with the 48 dp ink disc and paper `BoardIcons.check` over it.
  - Wrap it in `IgnorePointer` and `ExcludeSemantics`.
  - **`CameraPane`** gains `Widget Function(Rect guide)? flight`. The pane adds it to its stack above the guide and
    below the row and body, so the card and the top row always paint over it. It also adds a `GlobalKey` for the
    guide's rect.
  - **`ScanScreen`** keeps `_flightFor` (the `Saved` card being flown) and a `GlobalKey _countKey` on the counter's
    `$matched / $size` text, or on the any-quiz counter's first line.
    - In `_onFlow`, a `Saved` card sets `_flightFor`. Any other card clears it.
    - The flight's `onDone` clears it.
    - A `ValueKey(card)` restarts the flight for a new `Saved`.
  - The counter text gets a one-shot bump: a `TweenAnimationBuilder` keyed by the matched count, 1 to 1.15 to 1,
    80 ms. Under `disableAnimations` there is no bump, and the 22 dp check (`Key('saved-tick')`) shows before the
    number for 1.5 s.
  - `autoScan`'s `busy` is unchanged. Don't add the flight to it.
- [ ] **Goldens:**
  - `saved_flight_0`, `saved_flight_200` and `saved_flight_450`: pump to those times, with a fixed sheet image from
    `test/screens/assets`.
  - `saved_static` (reduced motion).

  Compare them with the `SavedAnimation` board's frames 1, 2, 4 and the static frame. Every other camera golden stays
  unchanged.
- [ ] Run `flutter test test/screens`, then commit:
  `feat(app): a saved sheet flies into the count, a tick with reduced motion (scan-lists Task 2)`.

## Task 3: Classes and Home order (`ListOrder`, §2.3)

> **Owner, 2026-12-06 (as built):** no "Sort" label; Classes' "Changed" heading is "Date" (headings Date and Name,
> default newest first, TalkBack "Date, sorted newest first"); Home went back to its previous design, with no strip,
> no order and its old goldens and `home_test`. Schema 9 and `changed_at` stay. Where the steps below say Home,
> `homeSections` with an order, `SortKind.changed` or `SortStrip`, read the spec's "Owner, 2026-12-06 (as built)".

**Files:**
- `app/lib/data/db.dart`, then regenerate `db.g.dart`
- `app/lib/data/quiz_data.dart`: `homeSections` takes the order
- `app/lib/widgets/student_filter.dart`: `SortKind.changed`, `SortKind.date`, and a `SortStrip` widget
- `app/lib/screens/class_lists_screen.dart`
- `app/lib/screens/quizzes_screen.dart`
- `app/test/data/persistence_test.dart`
- `app/test/data/restore_test.dart`
- `app/test/data/list_order_test.dart` (new)
- `app/test/data/home_test.dart`
- `app/test/screens/class_lists_screen_test.dart`
- `app/test/screens/quizzes_screen_test.dart`
- `app/test/screens/list_order_golden_test.dart` (new)

- [ ] **Test first, the migration** (`persistence_test.dart` has the v1–v8 fixtures; add a v8 one with 2 classes, 2
  quizzes, sheets and students that have `added_at`):
  - After opening, `user_version` is 9.
  - `quizzes.changed_at` equals the later of `created_at` and the newest sheet's `created_at`.
  - A class with dated students gets their latest date. A class without stays NULL.
  - `sqlite_master` lists the 11 triggers by name (see below).
  - A fresh `AppDb.memory()` has the same triggers.
- [ ] **Test first, the triggers** (`list_order_test.dart`). Set `changed_at` to 0 by `customStatement` first, so
  the seconds don't matter, then check that each call sets it to non-zero on the right row and leaves the others
  at 0:
  - classes: `addClassList`, `renameClassList`, `addStudent`, `addStudents`, `updateStudent`, `removeStudent`, and a
    student moved between classes (both classes change);
  - quizzes: `addQuiz`, `updateQuiz`, `renameQuiz`, `markPrinted`, `setQuizDate`, `setKey`, `setPassPercent`,
    `setRetakeRule`, `setQuizClasses`, `addSheet`, `setResolved`, `setSheetStudent`, `setSheetClass` and
    `deleteSheet`.

  `updateQuiz` must finish, so there is no recursion. Scanning a quiz for class A doesn't change class A.
- [ ] **Test first, backups** (`restore_test.dart`):
  - A v8 backup restores, and the restored database has the triggers and a backfilled `changed_at`.
  - `backupContents` on a v9 file returns its counts.
  - It returns null for a v9 file whose `quizzes` lacks `changed_at` (tamper with it).
- [ ] **Make it pass.**
  - Add `DateTimeColumn get changedAt => dateTime().nullable()();` to `Quizzes` and `ClassLists`. Set
    `schemaVersion` to 9.
  - Add `static const _triggers = [...]`, 11 `CREATE TRIGGER IF NOT EXISTS` statements. `now` is
    `CAST(strftime('%s','now') AS INTEGER)`:
    - `class_changed`: AFTER UPDATE ON class_lists WHEN NEW.changed_at IS OLD.changed_at, for that row.
    - `class_added`: AFTER INSERT ON class_lists, for that row.
    - `student_added`: AFTER INSERT ON students, for NEW.class_list_id.
    - `student_changed`: AFTER UPDATE ON students, for NEW.class_list_id and OLD.class_list_id.
    - `quiz_changed`: AFTER UPDATE ON quizzes WHEN NEW.changed_at IS OLD.changed_at, for that row.
    - `quiz_added`: AFTER INSERT ON quizzes, for that row.
    - `sheet_added`: AFTER INSERT ON sheets, for NEW.quiz_id.
    - `sheet_changed`: AFTER UPDATE ON sheets, for NEW.quiz_id and OLD.quiz_id.
    - `sheet_removed`: AFTER DELETE ON sheets, for OLD.quiz_id.
    - `quiz_class_added` and `quiz_class_removed` on `quiz_classes`, for its quiz_id.

    The test reads the names from `_triggers` (make it `@visibleForTesting`), not from a hand count.
  - `migration` gains `onCreate: (m) async { await m.createAll(); for (final t in _triggers) await customStatement(t); }`.
  - `from < 9`, inside the existing transaction:
    - add both columns;
    - run the triggers;
    - backfill quizzes with `UPDATE quizzes SET changed_at = (SELECT MAX(t) FROM (SELECT quizzes.created_at AS t UNION ALL SELECT created_at FROM sheets WHERE sheets.quiz_id = quizzes.id))`;
    - backfill classes with `UPDATE class_lists SET changed_at = (SELECT MAX(t) FROM (SELECT added_at AS t FROM students WHERE class_list_id = class_lists.id UNION ALL SELECT removed_at … UNION ALL SELECT left_at … UNION ALL SELECT back_at …))`.

    Run the backfill **after** the triggers exist, and check that the backfill UPDATE's own trigger (`class_changed`
    / `quiz_changed`) is skipped because `changed_at` changed. Test it: a backfilled class with no students stays
    NULL.
  - `backupContents`: add `if (version >= 9) SELECT changed_at FROM backup.quizzes LIMIT 0` and the same for
    `backup.class_lists`.
- [ ] **Test first, the order (data).**
  - `homeSections(all, order)`. The `ListOrder` enum is `changed`, `name` or `date`, with `down`:
    - Changed, down: newest `changed_at` first, NULL last, ties by `compareMade` newest first.
    - Name, up: `foldName` A to Z.
    - Date, up: soonest first, undated last both ways.
  - The split between Coming up and Marked is unchanged.
  - The existing `home_test.dart` expectations move to `ListOrder.date`, except Marked, which becomes soonest first
    under Date up. Update that expectation, and say so in the commit.
- [ ] **Test first, the screens.**
  - Classes opens with "Changed" ink and an arrow down, and the newest class first.
  - Tapping Name gives A to Z (`semanticsLabel` "Name, sorted A to Z"). A 2nd tap gives Z to A.
  - Home opens Changed, newest first, inside both sections. The Scanning card is unchanged.
  - Search keeps the order.
  - With no class, no strip shows.
  - `expectGuidelines` passes, and every heading is at least 48 × 48.
- [ ] **Make it pass.**
  - Add `SortKind.changed` (`low` 'newest first', `high` 'oldest first', where `down` means newest first) and
    `SortKind.date` ('soonest first', 'latest first'). Fix the unsorted hint so it names what the first tap does.
  - Add `SortStrip({required List<SortHeading> headings})`: a `Semantics(container: true, label: 'Sort')` row, 48
    high, made of "Sort" in muted 12 and the headings with 16 between them. It wraps at big text.
  - `ClassListsScreen` keeps `(ListOrder, bool down)` state, defaulting to changed and down. It sorts `shown` in Dart
    with `foldName`, `changedAt` and `id`. The strip goes between Import Excel and "Swipe left to edit".
  - `QuizzesScreen`: the same, passing the order to `homeSections`. The strip goes above the first section, under
    the backup card.
- [ ] **Goldens:**
  - `classes_sorted_changed` and `classes_sorted_name_dark`;
  - `home_sorted_changed` and `home_sorted_changed_dark`.

  Compare them with the `ListOrder` boards. `classes_*` and `home_*` goldens that already exist change only by the
  strip. Name each one changed in the commit message.
- [ ] Run `flutter test test/data test/screens`, then commit:
  `feat(app): classes and quizzes open with the most recently changed first; sort by name or date (scan-lists Task 3)`.

## Task 4: Remove on an opened sheet (`RemoveSheet`, §2.4)

**Files:**
- `app/lib/screens/student_sheet_screen.dart`
- `app/lib/screens/check_screen.dart`: `_remove` gets the same error handling
- `app/lib/widgets/remove_sheet_dialog.dart` (new): one dialog for both screens
- `app/lib/screens/scan_flow.dart`: `forget(int sheetId)`
- `app/lib/screens/scan_screen.dart`: await the sheet screen and `forget`
- `app/test/screens/remove_sheet_test.dart` (new)
- `app/test/screens/student_sheet_golden_test.dart`

- [ ] **Test first** (`remove_sheet_test.dart`):
  - A matched sheet, an unmatched sheet and a sheet with no key each show "Remove this sheet" at the end of the
    page (scroll to it).
  - Tap shows "Remove this sheet?" and the body, exactly.
  - With 1 other try, the body ends "The other try stays.". With 2, it ends "The other 2 tries stay.".
  - Cancel keeps the sheet.
  - Remove deletes the sheet and its `sheet_photos` row, pops the screen, and shows "Sheet removed." on the screen
    below.
  - A db whose `deleteSheet` throws (override it in a test subclass of `AppDb`) shows "Couldn't remove the sheet. Try
    again." The screen stays, and the sheet is still there.
  - Removing try 2 of 3: the student's report lists 2 tries, the old try 3 now "try 2".
  - The check screen's Remove shows the same failure line on a throwing db.
  - Scanner: open a `CheckQuestion` sheet from the card and remove it. "1 sheet saved so far" (any-quiz) drops to 0
    sheets, and a `movedThisVisit` id that is removed is forgotten.
- [ ] **Make it pass.**
  - `Future<bool?> confirmRemoveSheet(BuildContext context, {required int otherTries})` holds the dialog of §3. Remove
    is a `FilledButton` with `backgroundColor: p.red`.
  - The check screen calls it with `otherTries` from `sheetsOfStudent` (0 when unmatched).
  - In the sheet screen, put a `TextButton.icon(icon: BoardIcons.trash(size: 18, color: p.red), label: 'Remove this sheet')`
    after the answers, padded `gutter`, with `minimumSize` 48 and red text.
  - On confirm: capture `ScaffoldMessenger.of(context)` and the navigator, then
    `try { await db.deleteSheet(id); messenger.showSnackBar('Sheet removed.'); nav.pop(true); } catch (_) { messenger.showSnackBar("Couldn't remove the sheet. Try again."); }`.
    The snackbar lives on the root messenger, so it shows on the screen below. The pop result `true` means removed.
  - `ScanScreen.onFix` awaits the push, and on `true` calls `_flow.forget(c.sheet.row.id)`. No other caller needs the
    result: their screens reload from the database through `Live`.
  - `ScanFlow.forget(int id)` removes `id` from `_savedIds` and `_moved`, then calls `notifyListeners()`.
    `savedThisVisit` is `_savedIds.length`, so it follows.
- [ ] **Goldens:** `sheet_remove_button` (scrolled to the end) and `sheet_remove_confirm_tries` (the 2-tries
  dialog), each light and dark. Compare them with the `RemoveSheet` boards.
- [ ] Run `flutter test test/screens test/data`, then commit:
  `feat(app): remove a sheet from its own screen, never silently (scan-lists Task 4)`.

## Review (Opus)

- Read every `catch` the tasks added.
- Check that the flight cannot cover a problem card (Task 2), and that no trigger can loop (Task 3).
- Run the full `flutter test`, and check that no golden changed that a task did not name.
