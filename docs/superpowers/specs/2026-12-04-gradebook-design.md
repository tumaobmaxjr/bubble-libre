# Gradebook export: design

Source: the release review of 2026-12-04, item 2.1 (the review file is gone; this follows the brief's summary), with
the owner's decisions. Boards: `2026-12-04-gradebook/*.dc.html`, in the tokens, type and components of
`2026-12-04-quick-wins/`. Rules reused as they are: `2026-12-04-quick-wins-design.md` §5 (Missed counts as 0 once
Done; Excused and Exempt left out; Not on the list yet) and `2026-12-02-retakes-design.md` (counted try).

**What it is.** An Excel file with one tab per class: a row per student, a column per quiz, the scores the app shows.
A teacher pastes it into a school form. It is not a backup: it cannot be restored and it does not touch
`last_backup_at`. The per-sheet CSV on a quiz's Results stays as it is.

**No new colour in the app.** The class action is the Results screen's export icon; the Settings row is a `RuledRow`;
the sheet uses the backup sheet's parts and the existing `note` fill for its warning. The file uses the backup
workbook's styles plus three: a yellow `To check` cell (the palette's `needsYou`, `#FFE14D`), and two number formats.
Dark boards exist for every app screen; the Excel picture is a file, so it has one board.

## Boards

| Board | Shows |
|---|---|
| `ClassGradebook` / `ClassGradebookDark` | The class screen: the export icon in the app bar, left of Edit class, with its tooltip. The snack bars after the share menu and on failure |
| `SettingsGradebook` / `SettingsGradebookDark` | Settings > Your data: the new first row `Export gradebook`, and its off state with no classes |
| `GradebookSheet` / `GradebookSheetDark` | The confirm sheet: one class with a score to check; every class from Settings; a class with no quiz scanned |
| `GradebookExcel` | The file as Excel opens it: Grade 8 Rizal with a retake, an Excused, a Missed 0, a late joiner, a quiz to check and a removed student |

## Decisions

### 1. Where

1. **Class screen.** An icon button in the app bar, left of Edit class: `BoardIcons.export`, 48 × 48, tooltip and
   label `Export gradebook`. It writes that class. Hidden while the class has no students (the page already says
   `No students yet`).
2. **Settings.** The first row of **Your data**, above **Back up to a file**: icon `BoardIcons.list`, title
   `Export gradebook`, line 2 `Every class, one tab each`. It writes every class, one tab each. With no class lists
   the row is off: muted, no chevron, line 2 `No classes yet`, read as `Export gradebook, no classes yet`.
3. **Both open the same confirm sheet**, then make the file behind the progress dialog `Making the gradebook…`, then
   open the share menu, as backups do. A second tap while one runs does nothing (`runExclusive`, shared with backup and
   restore).

### 2. The confirm sheet

The backup sheet's layout: handle, eyebrow, title, body, an optional note, School and Teacher, the privacy line,
`Cancel` (outlined) and `Share file` (filled), both 56 high.

- **School and Teacher** are the backup's fields and prefs (`backup_school`, `backup_teacher`), prefilled and saved on
  Share. Blank is left out of the file.
- **The note says, before sharing, what is not final.** It uses the `note` fill and the warning glyph. It counts cells
  in the file that show no score because something is open, across every tab written:
  - `{n} score is still to check` / `{n} scores are still to check` — cells that read `To check` (a sheet to check,
    or a sheet not matched yet that may be the student's), with ` on {Quiz}` when they are all on one quiz;
  - `{Quiz} has no answer key yet.` / `{n} quizzes have no answer key yet.`
  The rest of the note: `Those cells say To check or No key yet, not a number, and those students have no average
  yet. Check them first if you need final grades.` Share stays on: a teacher may want the file now.
- **A class with no quiz scanned** (no quiz column, see §4) gets a soft note instead:
  `No quiz has sheets from this class yet. The file will list the students, with no scores.` From Settings, the soft
  note shows only when no class has a quiz: `No quiz has sheets yet. The file will list the students, with no scores.`
- Privacy line (shield, muted): `It has full student names and IDs. Share it only with school staff.`

### 3. The sheet layout (one tab per class)

Columns: **A** Last name, **B** First name, **C** Student ID, then one column per quiz (the score), then one column
per quiz (the percent), then **Average**, then **Result**. Scores come first so the raw scores paste into a class
record in one block, as school forms ask; percents follow as their own block.

| Row | A | B… | Quiz columns (score block) | Percent block | Average | Result |
|---|---|---|---|---|---|---|
| 1 | Class name (title, 20 bold) | | | | | |
| 2 | `School` | value | | | | |
| 3 | `Teacher` | value | | | | |
| 4 | `Exported on` | `December 4, 2026` | | | | |
| 5 | `Notes` | the legend sentence (below) | | | | |
| 6… | problem lines, only when they apply (below) | | | | | |
| gap | | | | | | |
| info 1 | `Quiz date` | | `Oct 24, 2026` (or empty with no date) | the same dates | | |
| info 2 | `Out of` | | max score, number; `No key yet` without a key | | | |
| info 3 | `Pass mark` | | `75%` (number 75, `0"%"`) | the same | the Average's mark (§5) | |
| info 4 | `Retake` | | `Highest try` / `Latest try`, only on a quiz with a retake quiz; the row is left out when no quiz has one | the same | | |
| info 5 | `Status` | | `Done` · `In progress` · `{n} to check` · `No key yet` | the same | | |
| head | `Last name` | `First name`, `Student ID` | quiz name | `{quiz name} %` | `Average` | `Result` |
| data | one row per student on the list, by last name as the Students tab | | | | | |
| gap, then | `Removed from the class: only quizzes with their sheet are shown`, then one row per removed student with a sheet | | | | | |

- **Legend (row 5, one line):** `Each score is the try that counts. Missed counts as 0 once the class's quiz is
  Done. Excused, Exempt and Not on the list yet are left out of the average. A cell that is To check or No key yet has
  no score, and that student has no average yet.`
- **Problem lines (rows 6…, label in A, bold text in B), each only if true:**
  - `To check` · `1 score on {Quiz} is still to check. Check it in the app, then export again for final grades.` /
    `{n} scores on {Quiz} are still to check. Check them in the app, then export again for final grades.`
    (several quizzes: `{n} scores on {k} quizzes are still to check. …`)
  - `No key yet` · `{Quiz} has no answer key yet, so it has no scores. Add the key in the app.`
  - `Not matched` · `{n} sheet(s) on {Quiz} is/are not matched to a student yet. Match them in the app.`
  - `Left out` · `{Quiz}, {Quiz}: no sheets from this class yet.` (quizzes on the class with no sheet and no mark)
  - `Left out` · `{n} quiz(zes) could not be read. They are still in the app.` (unreadable, as the backup's `onBad`)
- **Status** reads the column: `No key yet` if the quiz has no key; else `{n} to check` if any cell is `To check`;
  else `Done` if any cell is a Missed 0 or no cell is `Not scanned`; else `In progress`. It is the dashboard's Done in
  the cases the file can see; the plan pins it with the dashboard's own fixtures.
- **Header row:** 30 points high (40 px), bold white on ink (the backup's heading style), quiz headers wrap and are right-aligned.
- **Frozen:** every row through the header, and columns A to C. The rows between the title and the header are 15
  points high, so the frozen block leaves room for students.
- **Widths (characters):** A and B the longest name, clamped 12 to 30; C 15 (a 12-digit LRN); quiz and percent columns
  12, word cells shrink to fit; Average 10; Result 10. Rows 1–6 spill over the empty cells to their right.
- **Banding:** every other data row `soft`, as the backup.

### 4. Which quizzes

- Every quiz the class is on, oldest first (`compareQuizzes`: the quiz date, then the order made).
- **A retake quiz has no column** when its original is on the class: its tries count on the original's column, as on
  the Students tab (`classReports` already folds them). A retake quiz whose original is not on the class is its own
  column, as in the app.
- **Left out:** a quiz with no sheet and no mark from this class (not taken yet). It is named on a `Left out` line, so
  nothing is dropped in silence. An unreadable quiz is left out with its own line.
- A class with no quiz left: the tab has rows 1–5, the line `No quiz has sheets from this class yet.` in row 6, and the
  student rows with A–C only (no Average or Result).

### 5. The cells — 0 silent errors

A cell shows a number only when the app shows that number as final. Every other state is a word, never an empty cell.

| The app's result (`ReportRow`) | Score cell | Percent cell | Style |
|---|---|---|---|
| Passed | the counted try's score, number | percent, number with `0"%"` | plain |
| Below pass | score, number | percent | red bold |
| Missed, counts as 0 (`countsAsZero`) | number `0`, shown `0 · Missed` by the format `0;-0;"0 · Missed"` | `0` | red bold |
| Missed, not Done; Not scanned | `Not scanned` | `Not scanned` | grey |
| Not on the list yet (`notOnList`) | `Not on the list yet` | the same | grey |
| Excused / Exempt | `Excused` / `Exempt` | the same | grey |
| To check, Sheet not matched | `To check` | `To check` | yellow fill, bold |
| No key yet | `No key yet` | `No key yet` | yellow fill, bold |
| Counted try on a retake quiz of another length (`asPercent`) | text `{right}/{total} retake` | the percent, number | plain or red |

- **A sheet that can't be read** (or a sheet on a retake quiz that can't be read) makes its student's cell `To check`.
  Unmatched, it may be anyone's: every student on the list with no sheet on that quiz reads `To check`.
- **Numbers are the app's.** Scores use `fmtNum` (as the backup's `_shown`). A percent uses
  `shownPercent(percent, passPercent)`, so 74.6 under a 75 mark is 74, never 75.
- **Average:** the mean of the student's percent cells that are numbers (Passed, Below, Missed 0, retake). It is
  shown with `shownPercent(mean, mark)` and the `0"%"` format.
  - If any of the student's cells is `To check` or `No key yet`: Average and Result are `To check` (yellow). No
    number that may still change.
  - If no cell is a number: Average and Result are `No scores yet` (grey).
- **The Average's pass mark (`mark`):** the pass mark the quizzes share; when they differ, the mean of the pass marks of
  the quizzes in that student's average, rounded to a whole number. The `Pass mark` cell above Average shows the shared
  mark, or `Each quiz's` when they differ. (Question 2.)
- **Result:** `Passed` when the shown average ≥ mark, else `Below` (red bold).
- **Removed students** follow the same rules on the quizzes they have a sheet for. Their other cells are empty, the
  one place a cell may be: the section heading in A reads `Removed from the class: only quizzes with their sheet are
  shown`. Their Average uses only those quizzes.
- **Student ID** is always a text cell: leading zeros and 12-digit LRNs stay as typed. Names split as the backup
  does: at the first comma of `lastFirst(name)`; a name with no comma stays whole in Last name.
- A text cell is written by the existing writer (inline string, escaped), so `=…` names never run.

### 6. The file

- **Name:** one class: `{Class} gradebook {YYYY-MM-DD}.xlsx`. Every class: `All classes gradebook {YYYY-MM-DD}.xlsx`.
  `\ / : * ? " < > |` in a class name become `-`, as the Results CSV does.
- **Tab names:** the class name with `[ ] : * ? / \` replaced by `-`, trimmed, cut to 31 characters, never empty
  (`Class`). A name equal (ignoring case) to one already used gets ` (2)`, ` (3)`, cut so the whole stays ≤ 31.
  `History` becomes `History (2)`. Tab names are XML-escaped in `workbook.xml` (`&` in a class name).
- **Order of tabs:** classes by name, as `allClassLists`.
- **Read-only flag:** not set (unlike the backup): the teacher is meant to edit and paste.
- **No database part, no Read me tab.** The legend is in each tab.
- **Sharing:** the bytes go through `shareExportFile` (one file in `shared-csv`, earlier exports deleted first,
  cleared at the next launch) with the xlsx MIME type. Nothing leaves the phone unless the teacher sends it.

### 7. Privacy

- The sheet's line: `It has full student names and IDs. Share it only with school staff.`
- Settings' existing line under Your data (`Exports show names and IDs. Staff only.`) covers the new row.
- The file name holds the class name only, never a student's.

### 8. Size

- A class of 50 students and 40 quizzes is 50 × 83 cells: well under 1 MB of XML, tens of KB zipped. Every class of a
  teacher (10 × 50 × 40) stays under a few MB. Excel's limits (16,384 columns, 1,048,576 rows) are far away.
- The writer is fixed to handle columns past Z (`AA`, `AB`, …): 8 quizzes already need 22 columns, 12 need 30.
- XML building and zipping run in an isolate (`Isolate.run`), as the backup does; the reports are read first on the
  main isolate.

### 9. Old data

Nothing is stored and the schema does not change. The file is built from `classReports` on every export, so a database
from any version, or a restored backup, exports with today's rules. Students from before schema v8 count as on the
list for every quiz (§5 of quick wins). An unreadable quiz or sheet is left out and named on a `Left out` line.

## Copy

| Where | String |
|---|---|
| Class app bar, tooltip and label | `Export gradebook` |
| Settings row | `Export gradebook` / `Every class, one tab each` |
| Settings row, off | `Export gradebook` / `No classes yet`; reader `Export gradebook, no classes yet` |
| Sheet eyebrow | `{Class} · {n} quizzes` (`1 quiz`) · `All classes · {n}` |
| Sheet title | `Export gradebook` |
| Sheet body, one class | `An Excel file with a row for each student and a column for each quiz. Scores are the try that counts. Missed counts as 0 once a quiz is Done.` |
| Sheet body, all classes | `An Excel file with one tab for each class: a row for each student and a column for each quiz. Scores are the try that counts. Missed counts as 0 once a quiz is Done.` |
| Sheet note (see §2) | `{n} scores are still to check on {Quiz}.` · `{Quiz} has no answer key yet.` + `Those cells say To check or No key yet, not a number, and those students have no average yet. Check them first if you need final grades.` |
| Sheet soft note | `No quiz has sheets from this class yet. The file will list the students, with no scores.` |
| Sheet privacy | `It has full student names and IDs. Share it only with school staff.` |
| Sheet buttons | `Cancel` · `Share file` |
| Progress | `Making the gradebook…` |
| Snack, shared | `Gradebook shared` |
| Snack, unavailable | `Sent to the share menu` |
| Snack, dismissed | none |
| Snack, error | `Could not make the gradebook. Try again.` |
| File | see §3 to §5 |

## Edge cases

- **Two classes with the same name** (or the same after cutting to 31): `Grade 8` and `Grade 8 (2)`.
- **A class name of only `[]:*?/\`**: tab `Class`; file name `-- gradebook …` is fine.
- **A student in a retake but Missed on the original:** not Missed; the try counts (retakes §).
- **A retake quiz of another length** counted: text score `17/25 retake`, percent number. The Average uses the percent.
- **Highest try, the later try to check:** the cell is `To check` (`ReportRow` shows a try to check first), the
  student has no average. Matches the app.
- **A quiz shared by two classes:** each tab uses its own class's Done, as the app.
- **A student added and removed again:** follows `wasOnList`; nothing new.
- **No school or teacher:** rows 2 and 3 keep their labels with an empty value.
- **A quiz with no date:** the date cell is empty; order uses the order made.
- **An export while a scan is saving:** reads what is in the database at that moment.
- **Large text:** the sheet scrolls (`SingleChildScrollView`, as the backup sheet); buttons stay 56 high.

## Questions for the owner

1. **Percent block.** You asked for one column per quiz with the score "and percent". The design puts the scores in one
   block and the percents in a second block, so raw scores paste in one go. Keep both blocks, or scores only (the
   percent then shows only in Average)?
2. **Average with different pass marks.** When a class's quizzes have different pass marks, Result compares the
   average with the mean of those marks. Fine, or use one mark (the highest, or a class setting)?
3. **A student with one quiz to check** gets no Average or Result until it is checked (strict 0 silent errors). The
   app's summary instead shows the average of the rest with a note. Keep the strict file, or write the average of the
   rest with `(partial)`?
4. **Quizzes not taken yet** are left out and named on a `Left out` line. Keep them out, or show their columns with
   `Not scanned`?
5. **Removed students** with a sheet are listed under the table. Keep them, or leave them out of the gradebook (they
   stay in the backup)?

## Owner's answers (2026-12-04)

1. **Percent block:** keep both blocks, scores then percents.
2. **Different pass marks:** Result compares the average with the mean of the pass marks, as designed.
3. **A quiz still to check:** strict. No Average or Result; both cells say "To check" until it is checked.
4. **Quizzes not taken yet:** left out, and named on the "Left out" line.
5. **Removed students** with a sheet: listed under the table, as designed.
