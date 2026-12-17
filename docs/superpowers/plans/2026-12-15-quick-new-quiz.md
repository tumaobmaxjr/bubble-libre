# Quick New Quiz and Progress Bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A plain quiz is made in two or three taps from a summary card that remembers the last quiz, and every wait in the app shows a modern progress bar.

**Architecture:**
- **Progress bar:** the existing `withProgress` (a dialog with a spinner, in `lib/widgets/backup_sheet.dart`) becomes a shared `lib/widgets/progress.dart`. It draws a scrim, a thin top bar and a label pill, after a 300 ms delay. Every wait calls it.
- **Remembered settings:** a small data helper stores the last quiz's settings in prefs, and New quiz starts from them.
- **The form:** `QuizForm` gets a summary card and a "Quiz settings" sheet that holds the fields today's folded boxes hold, moved and not rewritten.

**Tech Stack:** Flutter, Riverpod, drift.

**Spec:** `docs/superpowers/specs/2026-12-15-quick-new-quiz-design.md`

## Global Constraints

- **Copy, word for word:**
  - "Create quiz", "Change ›", "Quiz settings", "Answer key: type it in";
  - "Answer key: scan a key sheet", "Answer key: set it later";
  - "No class yet", "N classes", "Pass N%";
  - "Answer key: N of M set" (Edit).
- **Progress:**
  - it shows after **300 ms** only;
  - it is indeterminate unless given a 0..1 value;
  - its semantics label is the work's label;
  - it respects reduced motion (`MediaQuery.disableAnimations`).
- **Remembered:** class ids, pass percent, key method, student ID digits, per page, section points. **Not** paper (the Settings pref).
- Opened from class B → B replaces any remembered class. A remembered class that no longer exists is dropped. A per-page that no longer fits falls back to 1.
- **Save draft is removed** from New quiz. Edit keeps Cancel and Save changes.
- **Environment:**
  - Flutter env: `export PATH=$HOME/development/flutter/bin:$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=$HOME/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`, run from `app/`.
  - Run one flutter process at a time.
  - Set `BL_PYTHON` for the openpyxl tests in the full gate.

## Review Focus

1. **A retake or duplicate** (`NewQuizScreen(from: …)`) takes its values from that quiz, never from the remembered ones.
2. **Remembered digits lower than a ticked class's longest ID:** `raiseDigits` still raises them, as today.
3. **A double tap on Create quiz** makes one quiz. The progress bar and the busy guard both hold.
4. **The progress overlay stays up** when the work throws, then closes, and the error snackbar still shows.
5. **Edit quiz on a locked quiz:** locked fields in the sheet stay locked, with the existing notes.

---

### Task 1: The progress bar

**Files:**
- Create: `app/lib/widgets/progress.dart`
- Modify: `app/lib/widgets/backup_sheet.dart`. Remove `withProgress` there and re-export it from `progress.dart`, so existing callers compile unchanged.
- Test: `app/test/widgets/progress_test.dart`, golden `app/test/widgets/goldens/progress_bar.png` (+`_dark`)

**Interfaces:**
- **Produces:** `Future<T> withProgress<T>(NavigatorState navigator, String label, Future<T> Function() work, {ValueListenable<double>? value})`. Same name and first three parameters as today.
- **Produces:** `class TopProgressBar extends StatelessWidget` with `({double? value})`. It is a 3 px tall bar, indeterminate when `value` is null.

- [ ] **Step 1: Failing tests**
  - Work that ends in 200 ms shows no overlay at any frame: no `TopProgressBar` is found.
  - Work that runs 1 s:
    - after 400 ms, `TopProgressBar` and the label text are found;
    - the route below gets no taps (the barrier is not dismissible);
    - after it completes, nothing is left.
  - Work that throws: the overlay closes, and `withProgress` rethrows.
  - With `value` notifier at 0.5, the bar's `LinearProgressIndicator.value` is 0.5.
  - With `disableAnimations: true`, the bar is a static full-width bar with no animation.
  - The golden at 400 ms of a 1 s work, light and dark.
- [ ] **Step 2: Run to see them fail.** `flutter test test/widgets/progress_test.dart` → fails (no file).
- [ ] **Step 3: Implement.**
  - Push a transparent, non-dismissible `PageRouteBuilder` after a 300 ms timer. Cancel the timer if the work ends first.
  - The route has:
    - a 30% scrim;
    - `TopProgressBar` under the status bar (`SafeArea`);
    - a centred label pill: rounded, with the palette `paper` colour and `sheetText(14)`.
  - Remove the route in `finally`.
- [ ] **Step 4: Run** the new tests, plus `test/widgets/backup_sheet_test.dart`, `test/screens/settings_screen_test.dart` and the gradebook sheet tests. Update the goldens that show the old dialog, and look at them.
- [ ] **Step 5: Commit** `feat(app): a modern progress bar for every wait (300 ms delay, top bar, label)`

### Task 2: Every wait uses it

**Files:**
- Modify:
  - `app/lib/screens/quiz_screen.dart` (`printQuiz`): wrap the PDF making, label "Making the sheets…";
  - `app/lib/screens/key_screen.dart` (`_print`): "Making the answer key…";
  - `app/lib/screens/student_report_screen.dart` (`_export`): "Making the report card…";
  - `app/lib/screens/class_lists_screen.dart` (`_importClass`): "Reading the class list…";
  - the class list save path, if it awaits more than a write: "Saving…".
- Test: extend each screen's test file with one case.

**Interfaces:**
- **Consumes:** Task 1's `withProgress`.

- [ ] **Step 1: Failing tests.** One per place: with a fake slow PDF maker or reader (an override returning after 1 s), the label text shows while waiting and is gone after.
- [ ] **Step 2: Run to see them fail.**
- [ ] **Step 3: Implement.** Wrap only the slow `await`. The print dialog itself (`printPdfProvider`) is not wrapped, because the system shows its own UI.
- [ ] **Step 4: Run** those test files.
- [ ] **Step 5: Commit** `feat(app): sheets, answer key, report card and class import show the progress bar`

### Task 3: Remembered quiz settings

**Files:**
- Create: `app/lib/data/quiz_defaults.dart`
- Test: `app/test/data/quiz_defaults_test.dart`

**Interfaces:**
- **Produces:** `typedef QuizDefaults = ({List<int> classIds, int passPercent, String keyMethod, int digits, int perPage, num? points});` with `keyMethod` one of `typeIn|scan|later`.
- **Produces:** `Future<QuizDefaults?> loadQuizDefaults(AppDb db)`. Null when nothing is stored. It drops class ids that no longer exist.
- **Produces:** `Future<void> saveQuizDefaults(AppDb db, QuizDefaults d)`. Stored as JSON in pref `last_quiz_settings`.

- [ ] **Step 1: Failing tests.**
  - The round trip of all fields.
  - Nothing stored → null.
  - A deleted class id is dropped.
  - Malformed JSON → null, no throw.
- [ ] **Step 2: Run to see them fail.**
- [ ] **Step 3: Implement** with `db.getPref`/`db.setPref`.
- [ ] **Step 4: Run** to see them pass.
- [ ] **Step 5: Commit** `feat(app): New quiz remembers the last quiz's settings`

### Task 4: New quiz: summary card, Quiz settings sheet, Create quiz

**Files:**
- Modify: `app/lib/widgets/quiz_form.dart`:
  - replace the Classes, Answer key and More options collapsibles and the pass-mark block with `_SummaryCard`;
  - add `showQuizSettingsSheet(...)`, a scrollable modal sheet titled "Quiz settings" holding, in order:
    - the classes list;
    - the pass mark;
    - `keyMethod` (when given);
    - the date;
    - ID digits;
    - per page;
    - points each;
    - instructions;
    - `moreExtra`;
    - Mix question types.
  - The sheet preview stays on the form, below the card.
- Modify: `app/lib/screens/new_quiz_screen.dart`:
  - start from `loadQuizDefaults`, except with `from` or for a retake;
  - an opened-from class replaces remembered classes;
  - drop `secondary: 'Save draft'`;
  - the primary is "Create quiz", which calls today's `_createThenKey` or `_createAndPrint` by key method, wrapped in `withProgress(…, 'Making the quiz…')`;
  - on success, call `saveQuizDefaults`;
  - remove the footer summary.
- Test: `app/test/screens/new_quiz_screen_test.dart`, `app/test/screens/key_before_print_test.dart`, `app/test/widgets/quiz_form_test.dart` (update). Goldens: `new_quiz_screen*`, `new_quiz_settings_sheet` (+dark, +big text).

**Interfaces:**
- **Consumes:** Task 1 `withProgress`, Task 3 `loadQuizDefaults`/`saveQuizDefaults`/`QuizDefaults`.
- **Produces:** `QuizForm` keeps its constructor. The `answerKey`, `keyMethod`, `keySummary` and `moreExtra` slots now render inside the sheet; `keySummary` feeds the card.

- [ ] **Step 1: Failing tests.**
  - **A fresh install:** the card reads "No class yet · Pass 70%" and "Answer key: type it in". Type a name, tap "Create quiz", and the Key screen opens with `thenPrint`. `last_quiz_settings` is stored.
  - **Second quiz:** the card shows the remembered class and pass mark, and Create quiz uses them, so the created quiz has the class and 80%.
  - **Opened from class B with A remembered:** the card names B only.
  - **Change › opens "Quiz settings":** setting the pass mark to 60% and closing updates the card to "Pass 60%".
  - **No name, then Create quiz:** the existing name problem shows and no quiz is made.
  - **An ID problem inside the sheet:** Create quiz opens the sheet at it.
  - **Double tap on Create quiz:** exactly one quiz.
  - **Duplicate (`from:`):** the card shows that quiz's classes and pass mark, not the remembered ones.
  - **Remembered digits 6 with a class whose longest ID is 8 ticked:** digits read 8.
  - **Goldens:** the New quiz light and dark, the sheet light and dark, and big text, all viewed.
- [ ] **Step 2: Run to see them fail.**
- [ ] **Step 3: Implement.** Move the existing field widgets into the sheet without changing their logic.
- [ ] **Step 4: Run** `test/screens/new_quiz_screen_test.dart test/screens/key_before_print_test.dart test/widgets/quiz_form_test.dart test/screens/large_text_test.dart test/screens/fewer_words_test.dart`. Update the goldens that changed and view each one.
- [ ] **Step 5: Commit** `feat(app): New quiz is a summary card from the last quiz and one Create quiz button`

### Task 5: Edit quiz in the same layout

**Files:**
- Modify: `app/lib/screens/edit_quiz_screen.dart`:
  - the card's key part reads "Answer key: N of M set" with Edit key;
  - the retake rule goes into the sheet (`moreExtra`);
  - Delete stays at the bottom;
  - the buttons stay Cancel and Save changes, with Save changes wrapped in `withProgress(…, 'Saving…')`.
- Test: `app/test/screens/edit_quiz_screen_test.dart`, `app/test/screens/retake_goldens_test.dart` (update), goldens `edit_quiz*`.

**Interfaces:**
- **Consumes:** Task 4's card and sheet, and Task 1.

- [ ] **Step 1: Failing tests.**
  - The card reads "Answer key: 2 of 20 set".
  - The retake rule is reached through Change ›.
  - **Locked quiz:** in the sheet, ID digits and per page show "Locked: sheets are out there".
  - Points each in the sheet still re-scores in place (the existing points test passes through the sheet).
- [ ] **Step 2: Run to see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the Edit quiz and retake tests, then update and view the goldens.
- [ ] **Step 5: Commit** `feat(app): Edit quiz uses the summary card and Quiz settings sheet`

### Task 6: Docs and full gate

**Files:**
- Modify: `CHANGELOG.md` (Unreleased, Changed): "Making a quiz takes fewer taps: it starts from your last quiz's class, pass mark and answer key, shown on one line you can change. Waits show a progress bar."

- [ ] **Step 1: Write the CHANGELOG lines.**
- [ ] **Step 2: Full gate.**
  - `flutter analyze` → "No issues found!".
  - `BL_PYTHON=<venv> flutter test -r failures-only` → all pass.
- [ ] **Step 3: Commit.** Then one fresh Claude reviewer on the whole branch, then a phone build for the owner.
