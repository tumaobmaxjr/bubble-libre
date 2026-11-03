# App redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the BubbleLibre Flutter app the "Instrument" look in light and dark, a Halide-style scan screen with one result card and beep/vibrate feedback, quiz dates, and class statistics (MPS, score chart, item analysis).

**Architecture:** Colours move from top-level constants into a `Palette` theme extension with light and dark values, so every widget reads `context.palette`. New pure-Dart logic lives in `lib/data/` (stats, home grouping) and is unit-tested. Screens are rebuilt on the existing `Live` / `TitledPage` / `RuledList` patterns. The engine and the capture gate are not changed; the only capture-layer addition is a torch toggle.

**Tech Stack:** Flutter 3 / Dart 3.13, Riverpod 3, Drift 2 (SQLite), Material icons (bundled), one Kotlin `MethodChannel` for beeps (Android `ToneGenerator`).

**Spec:** `docs/superpowers/specs/2026-11-04-app-redesign-design.md`

## Global Constraints

- Offline by construction: no `INTERNET` permission, no new network or analytics SDK, nothing fetched at runtime. No new pub dependencies in this plan.
- Do not change behaviour in `app/lib/engine/` (engine, `capture_gate.dart`, `camera_frames.dart`). The only allowed addition is `CaptureSource.setTorch` (Task 6).
- Yellow `#FFE14D` means "needs you" only (to check, needs review). Primary buttons are ink on light and near-white on dark, never yellow.
- WCAG AA: text 4.5:1 in both themes; touch targets ≥ 48 dp; screens usable at text scale 2.0 without overflow errors.
- Sentence case, no all-caps labels, no gradients, Material outlined icons on every action and status.
- Font stays Atkinson Hyperlegible Next with tabular figures (`sheetText`).
- Passing mark: percent ≥ 75. Score chart: 10 bands of 10 points. Stats count only sheets with a final score.
- Result card: clean result shows ~1.5 s, needs-a-check ~3 s.
- Sounds: saved = one short high beep + one vibration; needs a check = two lower beeps + double vibration; unreadable = nothing. Mode Sound / Vibrate / Both, default Both, remembered.
- Tests may change expected wording/layout where the redesign changes it on purpose; behavioural assertions must still hold. Regenerate goldens with `flutter test --update-goldens` only for screens this plan changes.
- All three stay green after every task: `cd app && flutter test`, `flutter test -d flutter-tester integration_test/flow_test.dart`, `flutter analyze`.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Don't push.

## Review Focus

- **Large system text (scale 2.0)** on the scan screen's result card and counter, and on Home's date tiles: no overflow, nothing clipped. Tests in Tasks 7 and 8.
- **Dark mode contrast** of muted text, red and the yellow pill on the dark background. Test in Task 1.
- **A quiz/class with no finished sheets** (none scanned, or all waiting for a check): stats show a clear empty state, no division by zero, an empty chart. Tests in Tasks 3 and 10.
- **Two scans in quick succession:** the second result replaces the first, and the first one's fade timer must not hide the second card early. Test in Task 7.
- **Upgrading a phone that has v1 data:** quizzes, sheets and class lists survive the schema bump, and old quizzes have null dates. Test in Task 2.

---

### Task 1: Light and dark palette

**Files:**
- Modify: `app/lib/theme.dart`, `app/lib/main.dart`, `app/lib/widgets/highlight.dart`, `app/lib/widgets/ruled.dart`, `app/lib/widgets/page.dart`, `app/lib/widgets/bubble.dart`, `app/lib/widgets/sheet_preview.dart`, and every screen that imports a colour constant (grep `sheetWhite|graphite|ruledBlue|pencilText|pencilGrey|ruleLine|faintMark|gradingRed`)
- Modify: `app/test/screens/harness.dart` (`pumpScreen` gains `Brightness brightness = Brightness.light`)
- Test: `app/test/contrast_test.dart`

**Interfaces:**
- Produces:
  - `class Palette extends ThemeExtension<Palette>` with fields `Color paper, ink, muted, rule, soft, red, needsYou, onNeedsYou`; `static const light`, `static const dark`.
  - `extension PaletteOf on BuildContext { Palette get palette; }`
  - `ThemeData bubbleLibreTheme([Brightness brightness = Brightness.light])`
  - `const cameraBlack = Color(0xFF0D0F10)` for the always-dark camera.
  - `sheetText(double size, {FontWeight weight, Color? color})`: colour now optional (inherits).
- Values: light `paper #FBFBF8, ink #1F2326, muted #62686E, rule #E4E6E8, soft #ECEDEB, red #B3261E`; dark `paper #151718, ink #F2F1EC, muted #A3A7AB, rule #2A2D30, soft #24272A, red #FF8A7A`; both `needsYou #FFE14D, onNeedsYou #1A1A1A`. Adjust a value only if the contrast test fails, and keep the hue.

- [ ] **Step 1: Write the failing test.** Replace `contrast_test.dart` bodies with, for each of `Palette.light` and `Palette.dark`:

```dart
expect(contrast(p.ink, p.paper), greaterThanOrEqualTo(7));
expect(contrast(p.muted, p.paper), greaterThanOrEqualTo(4.5));
expect(contrast(p.red, p.paper), greaterThanOrEqualTo(4.5));
expect(contrast(p.onNeedsYou, p.needsYou), greaterThanOrEqualTo(4.5));
expect(bubbleLibreTheme(b).extension<Palette>(), p);
expect(bubbleLibreTheme(b).textTheme.bodySmall!.color, p.muted);
```

- [ ] **Step 2: Run** `flutter test test/contrast_test.dart`. Expected: FAIL (`Palette` undefined).
- [ ] **Step 3: Implement.** Add `Palette` and the theme function. Filled buttons: background `ink`, foreground `paper`, pill shape (`StadiumBorder`), min height 54. `MaterialApp` gets `theme: bubbleLibreTheme()`, `darkTheme: bubbleLibreTheme(Brightness.dark)`, `themeMode: ThemeMode.system`. Replace each colour constant use with `context.palette.*`. `Highlight` becomes a solid rounded pill (`needsYou` background, `onNeedsYou` text, radius 6, padding 8×4), with no gradient. Delete the old constants.
- [ ] **Step 4: Run** `flutter test` and the flow test. Expected: contrast passes. Goldens fail only on look; regenerate them with `--update-goldens`, view the PNGs, and check that nothing is unreadable.
- [ ] **Step 5: Commit** `feat(app): light and dark palette`.

### Task 2: Schema v2: quiz dates and settings

**Files:**
- Modify: `app/lib/data/db.dart` (then `dart run build_runner build` to regenerate `db.g.dart`), `app/lib/data/quiz_data.dart`
- Test: `app/test/data/persistence_test.dart`

**Interfaces:**
- Produces:
  - `Quizzes`: `DateTimeColumn get quizDate => dateTime().nullable()()` and `DateTimeColumn get createdAt => dateTime().nullable()()`.
  - New table `Prefs` (`TextColumn key` primary key, `TextColumn value`).
  - `schemaVersion => 2`; `onUpgrade` from 1 adds both columns and creates `prefs`.
  - `addQuiz({..., DateTime? quizDate})` sets `createdAt: DateTime.now()`.
  - `Future<int> createQuiz(AppDb db, Map<String, dynamic> spec, {DateTime? quizDate})`
  - `Future<void> setQuizDate(int id, DateTime date)`: allowed on locked quizzes.
  - `copyQuiz` copies `quizDate`.
  - `Future<String?> getPref(String key)`, `Future<void> setPref(String key, String value)`.

- [ ] **Step 1: Write the failing tests** in `persistence_test.dart`:
  - `test('a v1 database upgrades and keeps its data')`: create a v1 file database with raw SQL (the v1 `CREATE TABLE` statements copied from the current generated schema), insert one quiz, class list, student and sheet, open with `AppDb.open(file)`, then expect `getQuiz(id)` keeps its name, `quizDate == null`, `createdAt == null`, and `sheetsFor(id)` has length 1.
  - `test('new quizzes record when they were made and their date')`: `createQuiz(db, spec, quizDate: DateTime(2026, 11, 10))`, then `quizDate == DateTime(2026, 11, 10)` and `createdAt` is within 5 s of now.
  - `test('a printed quiz can still change its date')`: `markPrinted`, then `setQuizDate` does not throw and is saved.
  - `test('prefs round-trip')`: `setPref('feedback', 'sound')`, then `getPref('feedback') == 'sound'`, and `getPref('x') == null`.
- [ ] **Step 2: Run** `flutter test test/data/persistence_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** as in Interfaces, then regenerate with `dart run build_runner build --delete-conflicting-outputs`.
- [ ] **Step 4: Run** the whole suite. Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): quiz dates and settings table (schema v2)`. In the commit body, note that issue #5 must take schema version 3.

### Task 3: Class statistics and item analysis

**Files:**
- Create: `app/lib/data/stats.dart`
- Modify: `app/lib/data/export_csv.dart`
- Test: `app/test/data/stats_test.dart`, `app/test/data/csv_export_test.dart`

**Interfaces:**
- Consumes: `SheetView` (`score`, `percent`, `grade.questions`, `toCheck`) from `quiz_data.dart`; `Template` / `Question.label`.
- Produces:
  - `const passPercent = 75.0;`
  - `class ClassStats { final int counted, waiting, passed; final double? mps, highest, lowest; final List<int> bands; }`: `bands` has length 10; band `i` holds percents in `[10i, 10i+10)`, with 100 in band 9. `highest` and `lowest` are scores in points.
  - `ClassStats classStats(List<SheetView> sheets)`
  - `class ItemStat { final String questionId, label; final int right, counted; final String? topWrong; final int topWrongCount; double get percent; }`
  - `List<ItemStat> itemAnalysis(List<SheetView> sheets, Template t)`: in question order; only questions with `maxPoints > 0`; only sheets with a final score. Right means `points == maxPoints`. A wrong blank response counts as `'Blank'`, and a list response is joined with `', '`.
  - `String itemAnalysisCsv(List<ItemStat> items)`: header `question,percent correct,most picked wrong answer,count`.

- [ ] **Step 1: Write the failing tests.** Build `SheetView`s from `SheetRow`s, following `csv_export_test.dart`'s helpers. Key all A on q1–q4; four sheets scoring 4/4, 3/4 (q2 = C), 2/4 (q2 = C, q3 blank), and one with an open flag.
  - `classStats`: `counted == 3`, `waiting == 1`, `mps` closeTo 75, `passed == 2`, `highest == 4`, `lowest == 2`, `bands[9] == 1`, `bands[7] == 1`, `bands[5] == 1`.
  - `classStats([])`: `counted == 0`, `mps == null`, `bands` all 0.
  - `itemAnalysis`: q2 has `right == 1`, `counted == 3`, `topWrong == 'C'`, `topWrongCount == 2`; q3 has `topWrong == 'Blank'`; q1 `percent == 100`.
  - `itemAnalysisCsv`: the second line is `1,100,,0` (q1's label is `1`; check the actual label in the template).
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): class statistics and item analysis`.

### Task 4: Home grouping and quiz progress

**Files:**
- Modify: `app/lib/data/quiz_data.dart`
- Test: `app/test/data/home_test.dart` (new)

**Interfaces:**
- Consumes: Task 2 `Quiz.quizDate` / `createdAt`.
- Produces:
  - `QuizSummary` gains `final ({String name, int scanned, int total})? latestClass`. This is the class of the most recent sheet (`createdAt`, then `id`); `scanned` counts its sheets matched to a student, and `total` is the class size.
  - `DateTime? QuizSummary.day`: `quizDate ?? createdAt`, date only.
  - `String todo(QuizSummary q)`: `'Not printed yet'` if `printedAt == null`, else `'Answer key not set'` if `keyJson == null`, else `'Printed, key set'` if no sheets, else `'${scanned} of ${total} scanned'`.
  - `({List<QuizSummary> comingUp, List<QuizSummary> done}) homeSections(List<QuizSummary> all, DateTime today)`: Coming up holds `day >= today`, soonest first. Done holds the rest, newest first, with `day == null` last.

- [ ] **Step 1: Write the failing tests** with fixed `today = DateTime(2026, 11, 4)`: quizzes dated Nov 10, Nov 4, Oct 28, and null. Expect `comingUp` to be [Nov 4, Nov 10] and `done` to be [Oct 28, null]. Write one `todo` test per branch, including "38 of 40 scanned" from a class of 40 with 38 matched sheets plus 1 unmatched.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): home sections and quiz progress`.

### Task 5: Beep and vibrate on scan

**Files:**
- Create: `app/lib/feedback.dart`
- Modify: `app/android/app/src/main/kotlin/org/bubblelibre/bubblelibre/MainActivity.kt`, `app/lib/app_state.dart`
- Test: `app/test/feedback_test.dart`

**Interfaces:**
- Consumes: Task 2 `getPref` / `setPref`.
- Produces:
  - `enum FeedbackMode { both, sound, vibrate }` (stored by `name` under pref key `'scan_feedback'`, default `both`).
  - `enum ScanSignal { saved, needsCheck }`
  - `class ScanFeedback { ScanFeedback(this.db, {MethodChannel channel = const MethodChannel('bubblelibre/feedback')}); Future<FeedbackMode> mode(); Future<void> setMode(FeedbackMode m); Future<void> signal(ScanSignal s); }`
  - `final scanFeedbackProvider = Provider<ScanFeedback>((ref) => ScanFeedback(ref.read(dbProvider)));`
  - Channel method `'beep'` with argument `'saved'` or `'check'`. On Android, `ToneGenerator(STREAM_NOTIFICATION, 80)`: `saved` → `TONE_PROP_BEEP` 120 ms; `check` → `TONE_PROP_BEEP2` 300 ms (two lower beeps). Vibration uses `HapticFeedback.heavyImpact()` once for saved, and twice 120 ms apart for check. Off Android, sound falls back to `SystemSound.play(SystemSoundType.click)`. A channel error is swallowed: feedback must never break a scan.

- [ ] **Step 1: Write the failing tests** with `TestDefaultBinaryMessengerBinding` mock handlers for the channel and for `SystemChannels.platform` (to record `HapticFeedback.vibrate` calls):
  - In mode `both`, `signal(saved)` gives one `beep('saved')` and one haptic.
  - In mode `sound`, `signal(needsCheck)` gives one `beep('check')` and no haptic.
  - In mode `vibrate`, `signal(needsCheck)` gives no beep and two haptics.
  - `setMode(sound)` then `mode() == sound`, and a fresh db gives `both`.
  - A channel handler that throws does not make `signal` throw.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement**, including the Kotlin `configureFlutterEngine` handler.
- [ ] **Step 4: Run.** Expected: PASS. Confirm the merged manifest has no new permissions: `grep -c uses-permission` on the merged manifest stays the same.
- [ ] **Step 5: Commit** `feat(app): beep and vibrate on scan`.

### Task 6: Full-screen camera layout and torch

**Files:**
- Modify: `app/lib/widgets/camera_pane.dart`, `app/lib/engine/capture.dart` (interface plus `CameraCaptureSource` / `FakeCaptureSource` only), `app/lib/screens/key_screen.dart` (new `CameraPane` arguments)
- Test: `app/test/screens/key_screen_test.dart` (its camera test), `app/test/engine/` as applicable

**Interfaces:**
- Produces:
  - `CaptureSource.setTorch(bool on) → Future<void>`. Camera: `setFlashMode(on ? FlashMode.torch : FlashMode.off)`. Fake: records into `List<bool> torch`.
  - `CameraPane({required Future<CaptureSource> source, required VoidCallback onShutter, bool busy = false, String? banner, Widget? top, Widget? card, Widget? trailing})`. Layout: the preview fills the screen on `cameraBlack`. Top row: back button plus `top`. Above the bottom bar: `card` if given, else `banner` as a neutral card, else the gate hint as a small pill. Bottom bar: torch toggle (left, `Icons.flashlight_on_outlined` / `flashlight_off_outlined`, tooltip `'Torch'`), shutter (centre, tooltip `'Scan sheet'` unchanged), `trailing` (right). All controls ≥ 48 dp.

- [ ] **Step 1: Write the failing test** in `key_screen_test.dart`: open the key's scan camera, tap tooltip `'Torch'`, and expect `fake.torch == [true]`; tap again and expect `[true, false]`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the whole suite. Expected: PASS (regenerate the camera goldens).
- [ ] **Step 5: Commit** `feat(app): full-screen camera with torch`.

### Task 7: Scan screen: counter, result card, feedback

**Files:**
- Modify: `app/lib/screens/scan_screen.dart`, `app/lib/screens/check_screen.dart`
- Delete: `app/lib/widgets/tally.dart` and its golden if nothing else uses them
- Test: `app/test/screens/scan_screen_test.dart`, `app/test/screens/scan_failure_test.dart`, `app/integration_test/flow_test.dart`, `app/test/screens/check_screen_test.dart`

**Interfaces:**
- Consumes: Task 5 `scanFeedbackProvider`, `ScanSignal`; Task 6 `CameraPane` slots.
- Produces:
  - `CheckScreen({required int quizId, required int classListId, int? onlySheetId})`: with `onlySheetId`, only that sheet's items are shown, and when they are done the screen pops back.
  - `_save` returns the saved sheet id (or null if kept-the-first). After a save, the screen loads that sheet's `SheetView` and shows:
    - Clean: card with the name, `'Saved'` and `'42/50'`, ~1.5 s, then `signal(saved)`.
    - Needs a check: yellow card with the name, the problem and `'Tap to fix now'`, ~3 s, then `signal(needsCheck)`. The problem is `'Check Q<label>'` for the first open flag, or `'Student ID not on the list'` if unmatched. Tap → `CheckScreen(onlySheetId: id)`.
    - Refused photo: the existing banner text in the card slot, with no signal.
  - The card uses a `Semantics(liveRegion: true)` wrapper so screen readers announce it.
  - `top`: pill `'N scanned'` (matched sheets in this class) and, if there is anything to check, a yellow pill `'N to check'` (v1 counting) that opens `CheckScreen` (tooltip `'Check'`).
  - `trailing`: feedback mode button cycling Both → Sound → Vibrate (icons `volume_up_outlined` + `vibration`, `volume_up_outlined`, `vibration`; tooltip `'Sound and vibration'` / `'Sound only'` / `'Vibrate only'`). Done is the back button.
  - A newer result cancels the older card's timer (keep one `Timer?` and cancel it on every new result).

- [ ] **Step 1: Rewrite the scan tests' expectations** (behaviour kept, wording new), using a recording `ScanFeedback` fake via `scanFeedbackProvider.overrideWithValue`:
  - After two scans as in the existing test: `find.text('12 scanned')`, the card shows `'Ben Cruz'` and `'Check Q7'`, and `find.text('1 to check')`. Signals recorded are `[saved, needsCheck]`.
  - `testWidgets('a newer result replaces the card and keeps its own time')`: scan a clean sheet, pump 1 s, scan a needs-check sheet, pump 1 s, and the needs-check card is still visible; pump 3 s and no card is visible.
  - `testWidgets('tap to fix now checks just that sheet')`: tap `'Tap to fix now'`, resolve, and you are back on `ScanScreen`.
  - `testWidgets('large text')`: `tester.platformDispatcher.textScaleFactorTestValue = 2.0`, scan once, then `expect(tester.takeException(), isNull)`.
  - Refused photo (`scan_failure_test.dart`): the banner text is shown, and no signal is recorded.
  - Keep `expectGuidelines` and the golden (regenerate).
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Update `flow_test.dart`'s scan expectations** to the new counter and card wording ('2 scanned', '1 to check', card text), and run it with `flutter test -d flutter-tester integration_test/flow_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): scan screen result card and counter`.

### Task 8: Home screen

**Files:**
- Modify: `app/lib/screens/quizzes_screen.dart`
- Create: `app/lib/widgets/charts.dart` (`ScoreBands`, used again in Task 10)
- Test: `app/test/screens/quizzes_screen_test.dart`

**Interfaces:**
- Consumes: Task 4 `homeSections`, `todo`, `QuizSummary.day/latestClass/average`; Task 3 `classStats` bands (pooled from `QuizSummary.sheets`).
- Produces:
  - `ScoreBands({required List<int> bands, bool compact = false, double? passPercent = passPercent})`. Bars are drawn with plain `Container`s/`CustomPaint`; bars below 75 use `palette.red`. When not compact, a pass line is labelled `'75% pass'`. It is wrapped in `Semantics(label: 'Score chart: …')` listing the non-empty bands, e.g. `'70 to 79%: 3 students'`.
  - Home layout: title `'Quizzes'`, class lists icon button (tooltip `'Class lists'`), sections `'Coming up'` / `'Done'` (headings omitted when empty). Rows have a date tile (`'Today'` or weekday short name over day number; month short name for Done), the quiz name, a `todo` line with an icon, and a trailing yellow count, or for Done, a compact `ScoreBands` plus the MPS `'78'`. The bottom button is `'New quiz'` with an add icon. Empty: `EmptyNote('No quizzes yet. Make one to print.')` unchanged.

- [ ] **Step 1: Write the failing tests:** seed quizzes as in Task 4 and pump Home with a fixed clock (pass `today` through a `@visibleForTesting` constructor parameter `QuizzesScreen({DateTime? today})`). Expect `'Coming up'` before `'Done'` in vertical order, `'Today'` on the Nov 4 row, `'Not printed yet'` text, `find.bySemanticsLabel(RegExp('Score chart'))` on the Done row, and text scale 2.0 with no exception. Keep `expectGuidelines` in light and in dark (`pumpScreen(brightness: Brightness.dark)`).
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the suite. Expected: PASS (regenerate the Home golden).
- [ ] **Step 5: Commit** `feat(app): home sorted by quiz date with score charts`.

### Task 9: Quiz date when making a quiz

**Files:**
- Modify: `app/lib/screens/new_quiz_screen.dart`, `app/lib/screens/sections_editor_screen.dart` (passes the date through to `createQuiz`)
- Test: `app/test/screens/new_quiz_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 `createQuiz(..., quizDate:)`.
- Produces: a `'Quiz date'` row under the name field (calendar icon, shows e.g. `'Tue, Nov 4'`, default today) opening `showDatePicker`. The picked date goes to `createQuiz`, and to `SectionsEditorScreen(quizDate:)` for Build your own.

- [ ] **Step 1: Write the failing test:** set the date via the picker to Nov 10, pick `'20 questions A–D'`, and expect the saved quiz's `quizDate == DateTime(2026, 11, 10)`. A second test expects that without touching the picker it is today.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): pick the quiz date`.

### Task 10: Quiz screen with stats

**Files:**
- Modify: `app/lib/screens/quiz_screen.dart`
- Test: `app/test/screens/quiz_screen_test.dart`, `app/integration_test/flow_test.dart`

**Interfaces:**
- Consumes: Task 3 `classStats`; Task 8 `ScoreBands`; Task 2 `setQuizDate`.
- Produces the layout:
  - Title, then a meta line with a calendar icon: quiz date (`'Tue, Nov 4'`, or `'No date'`) and `'Made Oct 30'` when `createdAt` is known. Tapping the date opens the date picker and calls `setQuizDate`.
  - Edit / Edit a copy becomes an icon button (`edit_outlined`) with the same tooltip text as v1's label.
  - Status tiles: `'Print'` (printer icon; `'Printed'`/`'Not yet'`; tap prints as v1), `'Answer key'` (key icon; `'Set'`/`'Not set yet'`; tap opens KeyScreen), and, only when something needs checking for the selected class, a yellow `'Check'` tile with `'N to check'` (opens CheckScreen).
  - Class picker: `ChoiceChip`s when the quiz has sheets from more than one class. Default is the class of the latest sheet.
  - Stats for the selected class: big MPS (`'81%'`, label `'Mean percentage score (MPS)'`), `ScoreBands`, and `'34 passed'`, `'49 highest'`, `'22 lowest'`. If `waiting > 0`: `'2 waiting for a check'`. If `counted == 0`: `'No finished sheets yet'` and no chart.
  - Rows `'Item analysis'` (opens Task 11) and `'Students'` (`'<class>, N students'`; opens ResultsScreen).
  - Bottom: `'Scan'` with the scan icon; disabled with `'Set the answer key first'` beneath when there is no key.

- [ ] **Step 1: Write the failing tests:** a quiz with 3 finished sheets (100, 95, 75 percent) shows `'90%'`, `'3 passed'` and the score chart semantics label. A quiz with no sheets shows `'No finished sheets yet'`. Tapping the date and picking Nov 12 saves it on a printed quiz. Two classes show two chips, and switching changes the MPS. Run `expectGuidelines` in both brightnesses and at text scale 2.0 with no exception.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Update `flow_test.dart`:** it now reaches Results via `'Students'`, and the line `'Period 3, 3 students, average 90%'` may change to the new Results header (keep checking the 90% average somewhere). Run the suite and the flow test. Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): quiz screen with dates and class stats`.

### Task 11: Item analysis screen

**Files:**
- Create: `app/lib/screens/item_analysis_screen.dart`
- Test: `app/test/screens/item_analysis_screen_test.dart`

**Interfaces:**
- Consumes: Task 3 `itemAnalysis`, `itemAnalysisCsv`; `shareCsvProvider`.
- Produces: `ItemAnalysisScreen({required int quizId, required int classListId})`.
  - Title `'Item analysis'`, subtitle `'<quiz>, <class>'`.
  - A `SegmentedButton` with `'Most missed'` (ascending percent, ties in question order) and `'All questions'`.
  - Rows show `'Q<label>'`, a meter bar (red below 75), and `'NN%'`; under it, when `topWrong != null`: `'Most picked <topWrong>, the key is <answer>'`.
  - Bottom: `'Save as CSV'` with a download icon, file name `'<quiz>, <class>, item analysis.csv'` (same character cleaning as ResultsScreen). With no finished sheets: `EmptyNote('No finished sheets yet.')` and the button disabled.

- [ ] **Step 1: Write the failing tests:** the Task 3 data shows Q2 first under Most missed with `'33%'` and `'Most picked C, the key is A'`. All questions puts Q1 first. Save as CSV passes the `itemAnalysisCsv` text to the fake share provider. Run `expectGuidelines`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): item analysis screen`.

### Task 12: Results list and a student's sheet

**Files:**
- Modify: `app/lib/screens/results_screen.dart`
- Create: `app/lib/screens/student_sheet_screen.dart`
- Test: `app/test/screens/results_screen_test.dart`, `app/test/screens/student_sheet_screen_test.dart`

**Interfaces:**
- Produces:
  - Results rows: score in red when `percent < passPercent` (was 50). Tapping any row opens `StudentSheetScreen(quizId:, sheetId:)`.
  - `StudentSheetScreen({required int quizId, required int sheetId})` shows the name, ID, big score `'42/50'` and percent, the name crop (`Image.memory`, semantics `'Handwritten name'`) when present, then one row per question: `'Q<label>'`, the student's answer (`'Blank'` if none), and a check or close icon (semantics `'right'`/`'wrong'`) with the key's answer when wrong. When `toCheck > 0`: a yellow `'Fix'` button opening `CheckScreen(onlySheetId:)`. Leave a one-line comment `// Evidence photo (issue #5) goes here.` at the spot under the score. No visible placeholder.

- [ ] **Step 1: Write the failing tests:** a sheet with q2 wrong shows `'Q2'`, `'C'`, semantics `'wrong'` and the key `'A'`. A flagged sheet shows `'Fix'`, and tapping it opens CheckScreen. In Results, 70% shows in `palette.red` and 80% does not.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the suite and the flow test. Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): open a student's sheet from results`.

### Task 13: Restyle the remaining screens

**Files:**
- Modify: `app/lib/screens/class_lists_screen.dart`, `class_list_screen.dart`, `sections_editor_screen.dart`, `key_screen.dart`, `check_screen.dart`, `app/lib/widgets/page.dart`, `app/lib/widgets/ruled.dart`
- Test: the existing tests of those screens, plus `app/test/widgets_golden_test.dart`

**Interfaces:**
- Produces:
  - `RuledRow` gains `IconData? icon` (leading, muted, 24 dp).
  - `TitledPage` titles are 30 sp w800, and the bottom button is pinned with a 16 dp gutter.
  - Each screen's actions and rows get outlined icons: class lists `groups_outlined`; import `file_upload_outlined`; add `add`; key `key_outlined`; check `flag_outlined`; print `print_outlined`; scan `document_scanner_outlined`.

- [ ] **Step 1: Add `expectGuidelines` in dark mode** (`pumpScreen(brightness: Brightness.dark)`) to one existing test per screen listed. Run: they fail wherever a hard-coded colour survives.
- [ ] **Step 2: Implement:** fix colours, add the icons.
- [ ] **Step 3: Run** `flutter test --update-goldens`, view each changed PNG under `test/screens/goldens/` and `test/goldens/`, then `flutter test`, the flow test and `flutter analyze`. Expected: all PASS and no analyzer issues.
- [ ] **Step 4: Commit** `feat(app): icons and new look on remaining screens`.

### Task 14: Try it on the phone

**Files:** none (verification only).

- [ ] **Step 1: Build** with `cd app && JAVA_HOME=~/development/jdk-21 PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH ~/development/flutter/bin/flutter build apk --release --target-platform android-arm64`. Expected: `Built build/app/outputs/flutter-apk/app-release.apk`.
- [ ] **Step 2: Install** with `~/Android/Sdk/platform-tools/adb install -r build/app/outputs/flutter-apk/app-release.apk`. Expected: `Success`.
- [ ] **Step 3: Check on the device:** `adb shell dumpsys package org.bubblelibre.bubblelibre | grep -i "android.permission"` lists no INTERNET. Take screenshots (`adb exec-out screencap -p > <scratchpad>/home.png`) of Home in light and dark (`adb shell cmd uimode night yes|no`), Quiz and Scan, and look at them.
- [ ] **Step 4: Delete the build output** with `rm -rf app/build` (the disk is low).
- [ ] **Step 5: Ask the owner** to scan a few printed sheets and confirm they hear and feel the two signals.
