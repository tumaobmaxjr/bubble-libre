# Quick wins before release: implementation plan

> **For agentic workers:** each task runs as a supervised Orca worker (Sonnet builds, Opus reviews). Steps use `- [ ]`.
> Work test first (superpowers `test-driven-development`): write the failing test, see it fail, then make it pass.

**Goal:** Five small changes from the release review:
- ID digits follow the class.
- A clear hint while scanning a stack.
- A backup reminder.
- A first-run guide.
- A Missed quiz counts as 0 once its class's quiz is Done.

**Architecture:**
- Schema v8 adds only `Students.addedAt`, `leftAt` and `backAt` (owner's choice after review). Two new prefs (`last_backup_at`, `backup_card_closed_at`) live in the existing `Prefs` table.
- Missed = 0 is worked out when shown: one shared rule, called everywhere an average is made.
- ID digits are checked from the students already loaded by New quiz and Edit quiz.
- The scan hint is text in the capture gate, plus one new hint value. The firing logic doesn't change.

**Tech Stack:** Flutter, drift/SQLite, Riverpod.

**Spec:** `docs/superpowers/specs/2026-12-04-quick-wins-design.md` (decisions, exact copy, edge cases, owner's questions)
and its boards in `docs/superpowers/specs/2026-12-04-quick-wins/`.

**Run:** from `app/`, run `~/development/flutter/bin/flutter test <path>`. Always export these first:
`PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=~/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`.
Unlimited native builds have OOM-killed the owner's desktop. Branch: `quick-wins`.

## Global Constraints

- Offline, with no INTERNET permission. No new runtime package.
- **0 silent errors:** reading of sheets doesn't change. Leave `engine/`, `app/lib/engine/` and `app/lib/sheet/`
  untouched. The one exception is the hint text and the new `ready` hint in `app/lib/engine/phone/capture_gate.dart`
  (Task 6). `report_card_pdf.dart` is changed only if the owner says yes (spec, question 3).
- Old data still opens: a version 7 database or backup with no new prefs opens and works. "No pref" means never backed
  up, and Missed = 0 is never stored.
- Copy comes exactly from the design doc. Plain English, no gendered words.
- Tap targets at least 48. Light and dark themes: check each new element in both. No new colour: use `Palette` only.
- Scores stay hidden in lists by default, as today. Home never shows a score.

## Review Focus

1. **Missed = 0 is the same number everywhere:** the student summary, the Students tab, Results, the dashboard quiz row,
   the printed card and the Excel Scores tab. A class that is not Done never makes a 0. Excused and Exempt never do.
   (Tasks 1, 2)
2. **Done is per class:** on a quiz shared by two classes, one Done and one not, only the Done class's Missed students
   count as 0. (Task 1)
3. **Blocked means blocked:** with digits below a ticked class's longest ID, Create and print and Save draft can't
   be pressed, by tap or by keyboard. On Edit quiz with sheets out, Save can't be pressed either. (Task 3)
4. **The backup date only moves on a real hand-off:** never on `dismissed` or an error. A restore sets it. (Task 5)
5. **The gate fires exactly as before:** `capture_gate_test.dart` and the frame fixtures pass unchanged. Only the hint
   text differs. (Task 6)

---

## Task 1: Missed counts as 0, the numbers (Sonnet)

- **Files:**
  - `app/lib/data/class_dashboard.dart`: the shared rule and `ClassQuizSummary`.
  - `app/lib/data/report.dart`: `_row`, `_reports` and `StudentReport.average`.
  - `app/lib/data/tries.dart` / `app/lib/screens/results_screen.dart`: the Results average.
  - `app/lib/data/backup_xlsx.dart`: the Scores tab and the Read me line.
  - Tests in `app/test/data/`.
- **Produces:**
  - One function, the only place the rule lives. For example `bool missedCountsAsZero(ClassQuizSummary s, {required bool newerQuizExists}) => s.done(newerQuizExists: newerQuizExists);`.
    Work out `newerQuizExists` exactly as `doneOnHome` and `screens/class_dashboard/load.dart` do. If the two differ,
    factor out one helper and use it in both. Don't add a third copy.
  - `ReportRow` for a Missed student on a Done class quiz keeps `result == ReportResult.missed`, and gains `right: 0`,
    `total: {the quiz's max score}` and `percent: 0`. Add `bool get countsAsZero => result == ReportResult.missed && percent != null;`.
    `StudentReport.average` then includes it with no other change. Check every reader of `percent` / `right` on a row:
    a Missed 0 must not turn into "Passed" or "Below" anywhere.
  - `ClassQuizSummary` average: a Done class's absent students add 0s to it. `average` needs `newerQuizExists`, so
    make it a method like `done`. Update the caller, `quizzes_hard_tabs.dart:64`.
  - Results Average (`results_screen.dart:104`): add one 0 per Missed student when the class is Done. Passed counts
    and bands stay as they are (spec 5.4). Results needs `newerQuizExists`: load it in the screen's `load`.
  - Excel Scores: a Missed 0 row reads Score `0`, Out of `{max}`, Percent `0`, Result `Missed`. Not Done stays
    `Not scanned`. Change the Read me line as in the spec.
  - If `QuizSummary.average` (`quiz_data.dart:252`) has no caller outside tests, delete it and its tests. Don't add the
    rule to it.
- **Tests (write first):**
  - A class quiz not Done: Missed is left out of the student average, the class average and the Results average.
  - Done (a newer quiz has a sheet from the class): Missed counts as 0 in all three, and in the Excel row.
  - Excused and Exempt: never a 0, Done or not.
  - Shared quiz: class A Done, class B not. Only A's Missed students count as 0.
  - Missed, then scanned: the score replaces the 0. A make-up sheet still to check makes the class not Done, so the
    others go back to being left out.
  - A removed student: no row, no 0. Removing one can make the quiz Done for the rest.
  - A retake quiz never makes a 0. A Missed student with a try on the retake quiz is not Missed.
  - A version 7 database from before this change opens, with the averages worked out by the new rule.

## Task 2: Missed counts as 0, the screens (Sonnet)

- **Boards:** `MissedZero`, `MissedZeroDark`.
- **Files:**
  - `app/lib/screens/student_report_screen.dart`: the row and the notes.
  - `app/lib/screens/class_dashboard/students_tab.dart`: the cell and the legend.
  - `app/lib/screens/results_screen.dart`: the line under the strip.
  - `app/lib/screens/class_dashboard/quizzes_hard_tabs.dart`: ` · {N} absent count as 0`.
  - `app/lib/widgets/mark_sheet.dart`: the Clear mark line.
- **Behaviour:**
  - Exactly as the spec, section 5, "Where it shows", and its copy table.
  - The summary row of a Missed 0 shows `0/20` in `red`, with `0% · Missed` under it, also `red`.
  - The Students cell: `0` (16/800, `red`) over `Missed` (11, `muted`). Its screen reader label is `Missed, counts as 0`.
    Tapping it opens the mark sheet, as Missed does today. With scores hidden it stays `Missed`.
  - Each note shows only when it applies.
  - The printed card: with no change in `app/lib/sheet/`, check that it prints `0 / 20`, `0%` and `Missed`, and that its
    average includes the 0. The extra note line waits for the owner (spec, question 3).
- **Tests (write first):**
  - Widget tests for each note: shown, and not shown.
  - The cell, in light and dark, and with scores hidden.
  - The Results line and the dashboard suffix (`1 absent counts as 0`, `2 absent count as 0`).
  - Goldens of the summary row and the cell in light and dark, viewed against the boards.

## Task 3: ID digits follow the class, and the no-class note (Sonnet)

- **Boards:** `NewQuizIdDigits`, `NewQuizIdDigitsDark`, `NewQuizNoClass`.
- **Files:**
  - `app/lib/widgets/quiz_form.dart`: `_digits` moves into More options, plus the summary line, the problem line, the
    raised note, the no-class note and `ClassChoice`.
  - `app/lib/screens/new_quiz_screen.dart` and `app/lib/screens/edit_quiz_screen.dart`: pass the longest ID per class,
    and add the problem to `ready`.
  - Tests: `new_quiz_screen_test.dart`, `edit_quiz_screen_test.dart`.
- **Produces:**
  - `ClassChoice.longestId` (int). Work it out from the students already loaded (`new_quiz_screen.dart:145`), only
    those with `removedAt == null`, as the length of the `studentId` text.
  - A getter, for example `String? idProblem` on `QuizFormValues` or the form state. Both screens add it to `ready`,
    and when it is set the footer `summary` shows `FormError(idProblem)`.
  - Ticking a class raises `digits` to `min(12, longestId)` when that is more. Unticking never lowers it.
  - The no-class note shows when `classIds` is empty, with the two strings from the spec. `Add a class` opens New class
    and comes back, as the Classes box's existing "Add a class" link does.
- **Rules:** spec, section 1, decisions 1 to 8 and the edge cases. The stepper keeps its 4 to 12 range and its locked
  text.
- **Tests (write first):**
  - Tick a class with 12-digit IDs: digits become 12 and the raised note shows.
  - Untick: still 12.
  - Lower to 6: the problem line, the footer error, and both buttons off.
  - `Use 12 digits` fixes it.
  - Two classes too long: both are named.
  - A class with IDs of mixed length uses its longest.
  - A removed student's long ID is ignored.
  - Over 12: the line, no button, blocked.
  - Edit quiz with sheets out: no raise, the locked line, Save off.
  - More options closed shows `· {N} ID digits`.
  - The no-class note: no class lists, and lists with none ticked. Create and print stays on.
  - A retake prefill keeps the original's digits.

## Task 4: First-run steps on Home (Sonnet)

- **Boards:** `HomeFirstRun`, `HomeFirstRunDark`.
- **Files:**
  - `app/lib/screens/quizzes_screen.dart`.
  - A small widget for the steps card, in the same file unless it grows past about 80 lines.
  - Its data: whether any class has a student, and whether any sheet exists. Load these with `quizSummaries`, or in a
    second `Live`. Keep it cheap: two `count` queries, not a list of rows.
- **Behaviour:**
  - The rules in spec, section 4.
  - On an empty Home the card replaces `EmptyNote('No quizzes yet. Make one to print.')`. With quizzes but no sheet it
    sits above Coming up. Once any sheet exists it is gone.
  - A done step shows a check in an `ink` disc, muted words and no button. Only the next step's button is filled. A
    later step's button is outlined.
  - The buttons open New class, New quiz, and Scan from Home (the bottom bar's Scan action).
  - A done step's screen reader label: `Step {n}, {title}, done`.
- **Tests (write first):**
  - Each mix of done steps, and which button is filled.
  - The card goes once a sheet exists.
  - A restored database with sheets never shows it.
  - The buttons open the right screens.
  - Goldens in light and dark, viewed against the boards.

## Task 5: Backup date, Settings line and the Home card (Sonnet)

- **Boards:** `SettingsBackup`, `SettingsBackupDark`, `HomeBackupCard`, `HomeBackupCardDark`.
- **Files:**
  - `app/lib/screens/settings_screen.dart`: move `_backUp` into one shared function, for example
    `Future<void> backUpToFile(BuildContext, WidgetRef)` in `app/lib/widgets/backup_sheet.dart`. Settings and the Home
    card both call it.
  - `app/lib/screens/quizzes_screen.dart`: the card.
  - The restore path in `settings_screen.dart`.
  - `app/lib/data/dates.dart`, if a "today / yesterday / N days ago" helper isn't there yet.
- **Produces:**
  - After the share, `last_backup_at` = now (ISO 8601) on `ShareResultStatus.success` or `unavailable`.
  - On `dismissed`, the snack bar from the spec.
  - On an error, the existing snack bar. The date stays the same.
  - After a successful restore: `last_backup_at` = now, and `backup_card_closed_at` is deleted, both in the new
    database.
  - `sheetsSince(DateTime?)`: a `count` of sheets with `createdAt` after the date, or all sheets when null.
  - `bool showBackupCard(lastBackup, closedAt, sheetsSince, now)`: a pure function, so the 7-day rules are tested
    without widgets.
- **Behaviour:**
  - Spec, section 3: the Settings second line, the card under the in-progress card (never during a search), `Not now`,
    and `Back up now`.
  - The card is a `soft` box with an `ink` filled button, the same in both themes.
- **Tests (write first):**
  - `showBackupCard`:
    - never backed up, with sheets: shows;
    - 7 days ago: doesn't show; 8 days ago: shows;
    - closed 3 days ago: doesn't show; closed 8 days ago: shows;
    - no sheets since: doesn't show;
    - a date in the future: reads as today.
  - The share: `success`, `unavailable`, `dismissed` and a throw each leave the right date.
  - A restore sets the date and clears the closed date.
  - The Settings lines: never, today, yesterday, N days ago, and `· N sheets since`.
  - Goldens of the card and of the Settings row in light and dark.

## Task 6: Stack scanning hint, step 1 (Sonnet)

- **Board:** `ScanHint`.
- **Files:**
  - `app/lib/engine/phone/capture_gate.dart`: the text only, plus the `ready` hint. This is the one allowed exception
    to the engine rule.
  - `app/lib/widgets/camera_pane.dart`: the pill style for the lift and ready hints, and the live region on ready.
- **Produces:**
  - `_taken` becomes `Got it. Lift the phone away, then show the next sheet.` Make it public (`CaptureGate.taken`) so
    the pane can style it.
  - A new `static const ready = 'Ready for the next sheet';`. It is set when the gate is armed again after a photo
    (auto or shutter) and the frame has no marker. It is cleared as soon as a marker is seen, when the normal hints
    resume.
  - `cutFirst` and `oneAtATime` still win.
  - `reset(armed: true)` after a refused photo does not show `ready`.
- **Pane:**
  - The `taken` hint: the existing dark pill with the lift glyph.
  - `ready`: a `paper` pill with `ink` text, 16/800, and the circle-check glyph, inside `Semantics(liveRegion: true)`.
  - The camera colours are the same in both themes.
- **Tests (write first):**
  - In `capture_gate_test.dart`, add: after a fire, the hint is `taken`; after 5 frames with no marker it is `ready`;
    after one frame with markers it is a normal hint.
  - Before any fire, an empty frame says `Show all four corner squares`.
  - After `takeNow()` and the sheet leaving, the hint is `ready`.
  - After `rearm()`, no `ready`.
  - Run every existing gate and camera-frame test unchanged, and they pass. The fired frames must be identical.
  - A widget test of the two pill styles.

## Task 7: Finish

- [ ] Opus reviews the whole branch against the boards and the Review Focus. Fix what it finds.
- [ ] Full `flutter analyze` and `flutter test`. Regenerate the goldens that changed and look at each one.
- [ ] Release note: add the line from the spec (section 5, copy table) to the release notes. If there is no file yet,
  create `docs/release-notes.md` with an `Unreleased` heading.
- [ ] Website: these change what users see (ID digits on New quiz, the scan hint, the backup line and card, first run,
  Missed = 0). With the owner's OK, open an issue in `tumaobmaxjr/bubblelibre-website` naming each change and the
  golden screenshots touched, so the site can be synced with `sync-with-app`. Its app-facts line "Excused and
  Exempt … are left out of the average" now has a pair: "a missed quiz counts as 0 once Done".
- [ ] Build the APK and install it on the Realme. The owner tests:
  - New quiz with a 12-digit class;
  - scan 5 sheets off a stack, watching for Lift and Ready;
  - back up from the Home card;
  - a fresh install's first run;
  - one Missed student on a Done quiz.
- [ ] Open a PR. Don't merge until the owner says so.
