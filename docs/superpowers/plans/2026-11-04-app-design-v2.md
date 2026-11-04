# App design v2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the Flutter app look and flow like the approved design canvas, including the features the canvas adds (per-quiz pass mark, classes assigned to a quiz, delete and duplicate a quiz, delete a class, a student list, report cards, a new item analysis, light mode by default, an app icon).

**Architecture:** One more schema step (v4) carries the new data: a pass mark per quiz and the classes assigned to it. Screens are rebuilt one feature at a time on the existing widgets, providers and `AppDb` methods, keeping the scanning engine and the auto-capture gate untouched. A bottom tab bar (Quizzes, Classes, Settings) becomes the app's shell.

**Tech Stack:** Flutter, drift (SQLite), flutter_riverpod, pdf + printing, share_plus, opencv_dart (unchanged). No new dependency without a step below that names it.

**Spec:** the design canvas https://claude.ai/code/artifact/ec75eba6-0dca-4ef3-930c-1673432bb01e, copied into `docs/superpowers/specs/2026-11-04-app-design-v2/` (one `.dc.html` per screen; `FlowMap.dc.html` says where every button leads). Open a file in a browser to see it; the HTML is the visual spec, the copy in it is the exact text. Earlier specs still hold where this one is silent: `docs/superpowers/specs/2026-11-04-app-redesign-design.md`, `docs/superpowers/specs/2026-11-03-bubblelibre-v1-app-design.md`.

## Global Constraints

- Offline by construction: no INTERNET permission, fonts bundled, nothing fetched at runtime (ADR-0006).
- Colours (light): paper `#FBFBF8`, ink `#1B1E21`, muted `#5A5F65`, hairline `#E3E5E1`, rule/outline `#C9CCD0`, soft fill `#F2F3F0`, needs-you `#FFE14D`, note fill `#FDFBEE`, red `#B3261E`. Dark keeps the redesign's dark palette, remapped to these roles.
- Type: Atkinson Hyperlegible Next only (already bundled). Screen titles 30/800, row titles 17/700, secondary 13 muted, small eyebrow 13/700 uppercase tracked 0.06em (the canvas uses it; follow the canvas).
- Buttons: pill (`999` radius). Primary = ink fill, paper text, 56 high. Secondary = 1 px `#C9CCD0` outline. Danger = 1 px red outline, red text. Tap targets ≥ 48 dp.
- Rows: 1 px `#E3E5E1` hairlines between rows, as the canvas draws them (this replaces the redesign's tone steps).
- New installs start in **Light**; Settings offers Light, Dark, System (stored in `prefs`, key `theme`).
- Pass mark is **per quiz**; new quizzes default to **70%**; preset chips 50, 60, 70, 75, 80; stepper by 5.
- Question count: presets 20, 50, 100 or custom **1–100**. Choices per question: T / F, A to C, A to D (default), A to E; "Mix question types" opens Quiz sections (`QuizSections.dc.html`), total questions 1–100.
- The scanning engine (`app/lib/engine/phone/**`), the capture gate and the evidence photo logic do not change.
- Report cards show only that student's scores, their average and the pass mark: **never a class average** (the user's comment on the canvas). A quiz the student's class took with no sheet for them is "Missed": no score, left out of the average.
- Android auto backup stays off (`android:allowBackup="false"`): moving phones is done with Settings' backup and restore files.
- Exported files carry full names and IDs: every export screen shows "Exports include full student names and IDs. Share them only with school staff."
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. All existing tests keep passing; goldens are regenerated only for screens a task changes, and each changed golden is looked at before committing.

## Review Focus

1. A phone upgraded from schema v3 keeps every quiz, sheet, photo and class, and old quizzes keep the grades they had (their pass mark becomes 75%, the old constant): Task 2 tests it.
2. Deleting a class that a quiz still uses: the quiz stays, loses that class, and its other classes' sheets survive: Task 2 tests it.
3. Changing a quiz's pass mark or key after scanning re-grades every sheet at once and the counts on Home, Quiz, Results and report cards agree: Task 5 tests it.
4. A student added to a class after a quiz was scanned shows that quiz as "Missed", not as a zero: Task 9 tests it.
5. A custom question count outside 1–100 or empty cannot be saved, and an unprinted quiz's count can change but a printed one asks to reprint: Task 4 tests it.

---

### Task 1: Light-first theme, settings, bottom tab bar

**Files:**
- Modify: `app/lib/theme.dart`, `app/lib/main.dart`, `app/lib/app_state.dart`, `app/lib/feedback.dart` (beep/vibrate prefs if not already split)
- Create: `app/lib/screens/home_shell.dart`, `app/lib/screens/settings_screen.dart`
- Test: `app/test/screens/settings_screen_test.dart`, `app/test/screens/home_shell_test.dart`

**Interfaces:**
- Produces: `final themeModeProvider` (`ThemeMode`, from pref `theme` = `light|dark|system`, default `light`); `HomeShell` with tabs `Quizzes` (existing `QuizzesScreen`), `Classes` (existing class lists screen), `Settings`; `SettingsScreen`; palette roles from Global Constraints on `context.palette` (`paper, ink, muted, hairline, outline, soft, needsYou, note, red`).
- Settings rows (copy from `Settings.dc.html`): Appearance Light/Dark/System; Beep, Vibrate switches; Paper size A4/Letter (pref `paper`, existing default from region); Pass mark row reading "Per quiz"; "Your data" note; "Back up everything to a file" (copies the SQLite file to a share sheet via `share_plus`, file name `bubblelibre-backup-YYYY-MM-DD.sqlite`); "Restore from a backup file" (`file_picker`; refuses a file that is not a BubbleLibre database; asks before replacing what is on the phone; an older backup is upgraded by the normal migrations on open); version line.

- [ ] **Step 1: Tests:** `a new install opens in light mode` (no pref → `ThemeMode.light`); `choosing Dark in Settings switches the app and survives a restart` (pref `theme` = `dark`); `the tab bar shows Quizzes, Classes and Settings and switches between them`; `back up shares one .sqlite file named bubblelibre-backup-<date>.sqlite` (fake share provider); `restoring a backup brings back its quizzes after asking first`; `a file that is not a BubbleLibre backup is refused and nothing changes`.
- [ ] **Step 2: Run** `cd app && flutter test test/screens/settings_screen_test.dart test/screens/home_shell_test.dart` → FAIL.
- [ ] **Step 3: Implement.** `main.dart` reads `themeModeProvider`; `HomeShell` uses a `NavigationBar`-free plain row styled as `Main.dc.html`'s nav (84 high, hairline top, icon + 11px label, current tab ink, others muted). Remove the class-lists icon from the Quizzes app bar (it moves to the tab).
- [ ] **Step 4: Run** all app tests → PASS (update goldens of screens whose palette changed; look at them).
- [ ] **Step 5: Commit** `feat(app): light by default, appearance setting, bottom tabs, settings screen`

### Task 2: Schema v4: pass mark per quiz, classes per quiz, deletes, duplicate

**Files:**
- Modify: `app/lib/data/db.dart` (+ regenerate `db.g.dart` with `dart run build_runner build`), `app/lib/data/stats.dart`, `app/lib/data/quiz_data.dart`, `app/lib/widgets/charts.dart` and every use of the `passPercent` constant
- Test: `app/test/data/persistence_test.dart`, `app/test/data/stats_test.dart`

**Interfaces:**
- Produces:
  - `Quizzes.passPercent` (`IntColumn`, default 70) — migration from v3 sets **75** on existing rows.
  - `QuizClasses` table (`quizId` → quizzes cascade, `classListId` → classLists cascade, primary key both). Migration backfills it from distinct `(quiz_id, class_list_id)` in `sheets`.
  - `AppDb`: `Future<List<int>> classesOf(int quizId)`, `Future<void> setQuizClasses(int quizId, List<int> classListIds)`, `Future<void> setPassPercent(int quizId, int percent)`, `Future<void> deleteQuiz(int quizId)` (sheets, photos, assignments, quiz — one transaction), `Future<void> deleteClassList(int id)` (its sheets, photos, students, assignments, the list — one transaction; quizzes stay), `Future<void> deleteStudent(int id)`, `Future<int> duplicateQuiz(int quizId, {required String name})` (new template id via `nextTemplateId`, same spec/key/pass mark/classes, unprinted, no sheets).
  - `stats` functions take `passPercent` from the quiz (drop the global constant; keep its value 75 only as the migration default).
- `schemaVersion => 4`.

- [ ] **Step 1: Tests:** `a v3 database upgrades to v4: quizzes get pass mark 75 and their scanned classes, nothing is lost` (build v3 with raw SQL like the existing v2 test); `deleteQuiz removes its sheets and photos and nothing else`; `deleteClassList keeps the quiz and other classes' sheets` (Review Focus 2); `duplicateQuiz copies key, pass mark and classes, not sheets`; `a 70% pass mark: 14/20 passes, 13/20 does not`.
- [ ] **Step 2: Run** `flutter test test/data` → FAIL.
- [ ] **Step 3: Implement** with drift `m.addColumn`, `m.createTable`, one `customStatement` INSERT…SELECT DISTINCT for the backfill, and `UPDATE quizzes SET pass_percent = 75`.
- [ ] **Step 4: Run** all app tests → PASS.
- [ ] **Step 5: Commit** `feat(app): schema v4: pass mark and classes per quiz, delete quiz and class, duplicate quiz`

### Task 3: Home (Quizzes tab)

**Files:** Modify `app/lib/screens/quizzes_screen.dart`; Test `app/test/screens/quizzes_screen_test.dart`.

**Interfaces:** Consumes Task 1 shell, Task 2 `classesOf`, `passPercent`.

Spec: `Main.dc.html`. Title "Quizzes" with a + (New quiz) icon button. **In progress** card (yellow): the quiz with the most recent scan that still has sheets left to scan or to check — name, "<class> · N sheets to check", progress bar "scanned / class size", button "Continue scanning" (opens Scan for that class). Sections "Coming up" (dated today or later, soonest first) and "Marked" (the rest, newest first), each row: date tile, name, one secondary line, chevron or the average (red when below that quiz's pass mark).

- [ ] **Step 1: Tests:** `the in-progress card shows the quiz being scanned and Continue scanning opens its class`; `no quiz in progress: no card`; `Marked shows each quiz's average, red below its own pass mark`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** all tests → PASS (goldens looked at).
- [ ] **Step 5: Commit** `feat(app): home with in-progress card, coming up and marked`

### Task 4: New quiz and Edit quiz

**Files:** Modify `app/lib/screens/new_quiz_screen.dart`, `app/lib/screens/sections_editor_screen.dart` (becomes the Quiz sections screen); Create `app/lib/screens/edit_quiz_screen.dart`, `app/lib/widgets/quiz_form.dart` (shared fields); Test `app/test/screens/new_quiz_screen_test.dart`, `app/test/screens/edit_quiz_screen_test.dart`, `app/test/screens/sections_editor_screen_test.dart`.

**Interfaces:** Consumes Task 2. Produces `QuizForm` (name, count, pass mark, choices, classes, date, key method) used by both screens.

Spec: `NewQuiz.dc.html`, `EditQuiz.dc.html`, `QuizSections.dc.html`. The form builds a spec with one section (`true_false`, or `options` with `options` 3/4/5) or the sections chosen on Quiz sections, and `student_id_digits: 6`, laid out by the existing `layoutSheet`. Key method: Type it in now (opens the Answer key after create), Scan a key sheet (opens the existing key scan), Set it later. Footer summary line ("35 questions · 1 class · 40 sheets will print on A4"), buttons Save draft / Create and print (prints via the existing PDF path, then opens the Quiz). Edit: same form plus the yellow note when sheets exist, "Danger zone" Delete this quiz (opens Task 5's delete sheet), Cancel / Save changes; saving a changed pass mark or key re-grades (grades are computed, so this is a write plus a refresh). Quiz sections (restyle of `SectionsEditorScreen`): one block per section with its question range, type (True / False, A to D, A to E) and count, Add a section, a summary (Total, Pass mark, To pass), Cancel / Use these sections. A section type an old quiz has but this screen does not offer (multi-select, ranking, code) is kept and shown read-only. A quiz with several sections shows "Edit sections" in place of the count and choices fields.

- [ ] **Step 1: Tests:** `create a 35-question A–E quiz for Malunggay at 70%: the template has 35 questions with 5 choices, pass mark 70, one class`; `custom count 0, 101 or empty disables Create` (Review Focus 5); `editing a printed quiz's count warns that sheets must be reprinted`; `Save draft makes an unprinted quiz`; `10 True/False + 20 A to D from Quiz sections makes one 30-question template, to pass 21 at 70%`; `sections totalling more than 100 cannot be used`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** all → PASS.
- [ ] **Step 5: Commit** `feat(app): new and edit quiz forms with pass mark, choices and classes`

### Task 5: Quiz page, options sheet, delete quiz

**Files:** Modify `app/lib/screens/quiz_screen.dart`; Create `app/lib/widgets/quiz_options_sheet.dart`, `app/lib/widgets/delete_quiz_sheet.dart`; Test `app/test/screens/quiz_screen_test.dart`.

**Interfaces:** Consumes Tasks 2 and 4.

Spec: `Quiz.dc.html`, `QuizMenu.dc.html`, `DeleteQuiz.dc.html`. Status strip Sheets / Answer key (tap → Task 6) / Scanned, progress bar with "N sheets left to scan" and "N need a check". "Classes taking it" rows (scanned of size, to check, average) → Results for that class; "Add a class" → Edit quiz. "Look closer" → item analysis with a one-line finding ("Q7 was missed by most of the class"). Footer: Check N (outline) and "Scan <class>" (primary). Options sheet: Edit quiz, questions and key; Print answer sheets again (with "N students have not handed one in"); Duplicate for another class (Task 2 `duplicateQuiz`, then Edit for the copy); Export results; Delete quiz (red, with "Also deletes its N scanned sheets"). Delete sheet: counts table, the not-yet-scanned note, Export results first, Keep this quiz (primary), Delete quiz and N sheets (danger) → Home.

- [ ] **Step 1: Tests:** `changing the pass mark in Edit updates the class row, Results and Home together` (Review Focus 3); `Delete quiz and N sheets removes it and returns Home`; `Duplicate opens Edit for an unprinted copy named "<name> (copy)"`.
- [ ] **Step 2–4:** FAIL → implement → all PASS.
- [ ] **Step 5: Commit** `feat(app): quiz page with classes, options sheet and delete`

### Task 6: Answer key screen

**Files:** Modify `app/lib/screens/key_screen.dart`; Test `app/test/screens/key_screen_test.dart`.

Spec: `AnswerKey.dc.html`. Strip: Answers set "N / M", Letter spread "A6 · B5 · C5 · D4", Re-scores (sheets already scanned). Yellow note when sheets exist. One row per question of letter pills (44×44, selected = ink). Rows of the 2 hardest questions (lowest share right, ≥ 1 sheet scanned) get the note fill, a yellow inset edge and "9 of 32 right". Footer: Scan key sheet / Save key. Keeps the existing scan-the-key path and the "fix before saving" rule.

- [ ] **Step 1: Tests:** `tapping C on Q7 sets it and Save key stores it`; `the letter spread counts the key`; `the two hardest questions are marked with how many got them right`.
- [ ] **Step 2–4:** FAIL → implement → all PASS.
- [ ] **Step 5: Commit** `feat(app): answer key grid with letter spread and hardest questions`

### Task 7: Scanning and Results

**Files:** Modify `app/lib/widgets/camera_pane.dart`, `app/lib/screens/scan_screen.dart`, `app/lib/screens/results_screen.dart`; Test `app/test/screens/scan_screen_test.dart`, `app/test/screens/results_screen_test.dart`.

Spec: `Scan.dc.html`, `Results.dc.html`. Scan: top pill "<class> · N / M", result card adds "ID … · saved, show the next sheet" and the percent, bottom bar torch / shutter / yellow "N to check". Results: Export (top), title, "<class> · N of M sheets scanned", strip Class average / Passed N / M / To check N, Score distribution with bands `<50, 50–69, 70–79, 80–89, 90+` and the quiz's pass mark line, chips By name / By score / Not scanned N (lists class students without a sheet), rows with name, "ID … · passed | below pass | needs a check", score; the privacy line at the end. Tapping a row opens the student's report (Task 9).

- [ ] **Step 1: Tests:** `Not scanned lists the class's students without a sheet`; `By score sorts high to low with needs-a-check last`; `bands count 5 sheets correctly at each boundary (49, 50, 69, 70, 90)`.
- [ ] **Step 2–4:** FAIL → implement → all PASS (engine untouched: `git diff --stat` shows nothing under `lib/engine/phone/`).
- [ ] **Step 5: Commit** `feat(app): scan pill and card, results with distribution and filters`

### Task 8: Item analysis

**Files:** Modify `app/lib/screens/item_analysis_screen.dart`, `app/lib/data/stats.dart`, `app/lib/data/export_csv.dart`; Test `app/test/screens/item_analysis_screen_test.dart`, `app/test/data/stats_test.dart`.

**Interfaces:** Produces `ItemFinding finding(ItemStats s)` → `(question, right, total, answer, mostChosenWrong, spread)` where `spread` is true when no wrong answer has more than half of the wrong picks.

Spec: `ItemAnalysis.dc.html`. Dark "Reteach this first" card for the hardest question: "Q7 · 9 of 32 got it right · The answer is C, but 18 students chose B. Likely a shared misunderstanding." (if `spread`: "Wrong answers are spread out."). List hardest first: Q, "answer C · most chose B" or "wrong answers spread evenly", "right / total" (red when below the quiz's pass mark), bar. Only questions below 75% right are listed, then "The other N questions were answered correctly by more than 75% of the class." Footer: Export item analysis (CSV: question, answer, right, total, percent, per-choice counts) with the privacy line.

- [ ] **Step 1: Tests:** `the reteach card names the hardest question and the wrong answer most chose`; `spread wrong answers say so`; `a quiz with no scanned sheets shows "Scan sheets to see which questions were hard"`; `the CSV has one row per question`.
- [ ] **Step 2–4:** FAIL → implement → all PASS.
- [ ] **Step 5: Commit** `feat(app): item analysis with a reteach finding and export`

### Task 9: Classes, students, report cards

**Files:** Modify `app/lib/screens/class_lists_screen.dart`, `app/lib/screens/class_list_screen.dart`; Create `app/lib/widgets/delete_class_sheet.dart`, `app/lib/screens/student_report_screen.dart`, `app/lib/sheet/report_card_pdf.dart`, `app/lib/data/report.dart`; Test `app/test/screens/class_lists_screen_test.dart`, `app/test/screens/student_report_screen_test.dart`, `app/test/sheet/report_card_pdf_test.dart`, `app/test/data/report_test.dart`.

**Interfaces:**
- Produces `Future<StudentReport> studentReport(AppDb db, int studentRowId)` in `report.dart`: `{student, className, rows: [(quiz, date, right?, total, percent?, result: passed|below|missed|toCheck)], average? (of scored rows), taken, assigned, passPercents}`; `Future<Uint8List> reportCardPdf(StudentReport r, {required String paper})`.

Spec: `Classes.dc.html`, `DeleteClass.dc.html`, `Students.dc.html`, `StudentReportAna.dc.html`, `ReportCard.dc.html`. Classes tab: title, "N classes · M students", search, rows "N students · M quizzes", swipe left → Rename / Delete (`Dismissible` with two actions or `flutter_slidable`-free custom; no new dependency), Delete sheet with counts (students, sheets, quizzes affected) → Export results first / Keep this class / Delete class and N sheets; "Import a class from CSV" (existing import). Class → Students: search by name or ID, the line "Averages in red are below the pass mark (N%) of the latest quiz, <quiz>.", rows "ID … · Average N%", in red with "· below pass mark" when under that mark, yellow "N to check". Student → in-app report: strip Average / Quizzes taken "2 of 3" / Pass mark (latest quiz's), rows per assigned quiz (Passed / Below pass / Missed / To check), the "missed quiz" note, footer Share PDF / Print. PDF: A4 or Letter from Settings, `[School name]`/`[Adviser name]` stay as blanks to write in by hand, table of quizzes, average of quizzes taken, quizzes taken, pass mark, remarks box, two signature lines. **No class average anywhere.**

- [ ] **Step 1: Tests:** `a student added after a quiz was scanned shows it as Missed and it is left out of the average` (Review Focus 4); `deleting a class shows its counts and removes it`; `the report card PDF has the student's name and each quiz, and no "class average"` (extract text with `pdf` package parsing or assert on the document model before render); `search finds 004217 by "0042"`.
- [ ] **Step 2–4:** FAIL → implement → all PASS.
- [ ] **Step 5: Commit** `feat(app): classes tab, students, delete class, report cards`

### Task 10: App icon and logo

**Files:** Create `app/assets/brand/mark.svg`, launcher PNGs under `app/android/app/src/main/res/mipmap-*/` (plus `mipmap-anydpi-v26` adaptive icon XML with foreground/background), `app/ios/Runner/Assets.xcassets/AppIcon.appiconset/*`; Modify `app/lib/screens/settings_screen.dart` (mark + "BubbleLibre 1.0" at the bottom).

Spec: `Logo.dc.html` (a camera viewfinder closing around one filled answer bubble; signal yellow `#FFE14D`, graphite `#1B1E21`, paper `#FBFBF8`; small-size variant with thicker strokes below 32 px). Copy the mark's SVG from that file. Generate PNGs with a tool already on the machine (`rsvg-convert`, ImageMagick or Python); commit the PNGs; add no app dependency.

- [ ] **Step 1:** Write the SVG; render 48/72/96/144/192 px and the adaptive foreground; look at each PNG.
- [ ] **Step 2:** `flutter build apk --release --target-platform android-arm64` builds; `aapt dump badging` shows the icon; delete `app/build` after.
- [ ] **Step 3: Commit** `feat(app): app icon from the BubbleLibre mark`

### Task 11: Whole flow and docs

**Files:** Modify `app/integration_test/flow_test.dart`, `app/README.md`, `docs/superpowers/specs/2026-11-04-app-redesign-design.md` (one paragraph: v2 supersedes the look; link to the canvas folder).

- [ ] **Step 1:** Flow test follows the new path: New quiz (20, A–D, 70%, one class) → type key → scan 3 fixture photos → check → Results (average, passed) → a student's report → delete the class → the quiz stays with no classes.
- [ ] **Step 2:** `flutter test`, `flutter test -d flutter-tester integration_test/flow_test.dart`, `flutter analyze` → all pass.
- [ ] **Step 3: Commit** `test(app): whole flow on the v2 design; docs`
