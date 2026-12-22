# Scan anywhere, Excel import, formal backup: design

**Status:** waiting for the owner's approval
**Screens:** canvas row "New plan: scan anywhere, import, backup", copied to
`docs/superpowers/specs/2026-11-06-scan-anywhere/`. The boards are the visual source of truth.
Live canvas: https://claude.ai/code/artifact/ec75eba6-0dca-4ef3-930c-1673432bb01e
**Differences found:** `2026-11-06-canvas-vs-app-differences.md`. The owner chose the canvas as the target.

## Build order

The app is well behind the canvas, so the work is in four parts. This document covers parts 1 and 2, built
together on one branch because the new scanner depends on part 1. Parts 3 and 4 get their own designs.

1. **Foundations**, in the section below: navigation, hidden scores, scanner problem cards, and the two data
   problems with students.
2. **Scan anywhere, Excel import, formal backup**: sections 1 to 4.
3. Later: class dashboard, scanned sheet, edit-quiz confirm, and the smaller differences.
4. Later: the answer sheet and its layouts, with a real-paper test.

**Where the app is better than the boards:** warnings about data, empty states and tips the app has and the
boards lack (marked **E** in the differences list) stay in the app, and the boards are updated to show them.

## Part 1: Foundations

Boards: `Main`, `Settings`, `Scan`, `ScanProblems`, `Results`, `EditClass`, and the score parts of `Quiz`,
`Students` and `StudentReportAna`.

### Navigation

The bottom bar becomes Quizzes, Scan (raised round button), Classes. Settings moves to a gear on the Quizzes
header, with a back arrow on Settings. The Scan button opens the any-quiz scanner, so it is added once that
scanner exists.

### Hidden scores

A new Settings switch, Privacy > "Show scores in lists", is off by default on new installs and upgrades.

| Place | Scores hidden (default) | Scores shown |
|---|---|---|
| Scanner card (superseded 2026-12-22: it shows the score) | Answers read, such as 20/20 | Always answers read, never a score |
| Home, Marked rows | "Done", "No key" (a quiz with no answer key) or "N to check" pill | Same; Home never shows a score |
| Quiz, class rows | To-check pill and chevron, or "Not started" | Same |
| Results rows | "••" with the eye-off icon | Score |
| Class student list | No average; a to-check flag only | Average |

Results also gets a per-visit "Show scores" button. Class-wide numbers on Results (average, passed, chart) stay
visible, as on the board. Opening a student shows their scores as today. Exports don't change.

### Scanner problem cards

Build the `ScanProblems` cards. A sheet is held in memory, unsaved, until its quiz and class are known and any
duplicate question is answered. Then it is saved, and only then can a matching card show.

- **Can't read this sheet:** replaces the raw engine messages, with Retake. Nothing is saved.
  It doesn't pause scanning: the camera retakes the same sheet by itself once it is steady, so a sheet that stays
  unreadable keeps the same card. The phone signals once for each sheet: again only when the camera has seen another
  sheet, or the teacher taps Retake. "Not on this phone" is the same.
- **No student ID** (already saved): Leave unmatched keeps it as "Sheet not matched". Pick student matches it.
- **Unknown ID** (already saved): Add to class adds a student with this ID to the sheet's class, after asking
  for the name. Pick student matches it.
- **Already scanned** (not saved yet): an in-scanner card with the saved time, Keep first and Replace, replacing
  the dialog. Keep first discards the new scan. Leaving the scanner or losing the app counts as Keep first.

**Pick student** lists students from every class using the quiz, grouped by class, with search. Picking one in
another class moves the sheet to that class, after the Already scanned check there. It doesn't get the moved
marker, because the teacher chose it.

The existing "Check Q9" card stays. The problem cards that save something (No student ID, Unknown ID, Already scanned) pause scanning until answered, like the ask cards, and while one is open the to-check pill is hidden, so the sheet it holds can't be changed from under it; if the sheet is changed or gone anyway, answering drops the card and saves nothing. Can't read and Not on this phone don't pause. The X on an
ask card means "not saved", which is why saved sheets use the different words "Leave unmatched".

### Removing a student keeps their scores

Today removal sends their sheets back to unknown and loses the score, which contradicts the board. Removal
becomes a marker on the student, kept in one upgrade transaction with the moved marker:

- A removed student leaves the class list, new-quiz counts and "missing" lists, and their ID no longer matches
  new scans.
- Their existing sheets stay linked. Results and reports keep their scores, with a "Removed" tag in Results.
- Adding the same ID to that class again, by hand, import or Add to class, brings the same student back with
  their scores. The newly entered name replaces the old one. Import's preview marks them as returning and counts
  them in "Add N students". Adding by hand shows a one-line notice first ("004217 was Ana Reyes, who was removed.
  Adding it brings them back with their scores, under this name.") and restores on the second tap, so a typo can't
  quietly take someone else's scores.
- Editing a student's ID to a removed student's ID is blocked, with a message saying whose it was.
- The "32 / 40" scanned count leaves removed students out of both numbers. Class-wide numbers on Results still
  include their sheets, because they took the quiz.
- The backup's Scores tab keeps a row for a removed student with a sheet, marked "Removed" in the Result column
  after their result. A removed student with no sheet for that quiz gets no row.
- The removal warning changes to say scores are kept. Deleting a class still deletes everything, as now.

### Editing a student

`EditClass` gets its student list with search, per-student Edit and Remove, Add student and "Delete this class".
Edit changes the name and ID, digits only and unique within the class. Sheets follow the student. Swipe to
remove and the other buttons on the class screen stay until part 3 replaces that screen.

## Why

Teachers scan stacks of sheets quickly, and stacks get mixed. Two mistakes happen: sheets from a
different quiz, and the right quiz with the wrong class selected. Today a sheet from another quiz is
refused with a technical message, and a student from another class is saved under the selected class
as "Student ID not on the list". The teacher then has to sort this out by hand.

Teachers mostly keep class lists in Excel, in their own column layouts, but the app only imports CSV
with ID then name. Teachers also want a backup they can read that looks formal.

Success: a teacher can scan a mixed stack without choosing anything, every sheet lands in the right
quiz and class or the app asks, and a wrong score is never saved silently.

## Goals

1. Scan any sheet from Home with no quiz or class chosen.
2. While scanning a chosen quiz and class, sheets that belong elsewhere are saved where they belong,
   and the teacher is clearly told.
3. Import a class list from Excel or CSV, with a guide first and a check before saving.
4. Keep the backup as Excel, and make it formal and easy to read.

## Non-goals

- No QR code and no change to the printed sheet. The four corner markers already carry the quiz ID, so
  sheets already printed keep working. The owner's QR idea was replaced by this, with their agreement.
- No importing edits made to a backup in Excel. The Excel sheets are for reading; Restore uses the
  stored database.
- CSV is not a backup format. CSV export of one quiz's results stays as it is.
- Half-page sheet work (design v3 Phase C) and the repo audit are separate.

## Anti-goals (a failure even if it works)

- A sheet saved under the wrong quiz or student with no sign to the teacher.
- A sheet moved on an uncertain reading.
- A student ID guessed, or a score shown while anything on that sheet is still to check.
- Any network use. The app stays offline with no INTERNET permission.
- Losing existing data on upgrade or restore.

## Constraints

- Parity rule: the phone may flag or refuse more than the Python engine, never less. How a page is
  read must not change.
- A sheet must belong to a class: `Sheets.classListId` is not nullable. An unmatched sheet still needs
  a class (see the rules below).
- Deleted quiz IDs are never reused.
- Student IDs are stored as text and may have leading zeros. Compare with the existing `studentWithId`
  and `studentIdKey`.
- Scores follow the hidden-scores table in part 1, including on moved cards.
- Copy is plain English for teachers, with no technical terms.

## 1. Where a scanned sheet goes

### Finding the quiz

The scanner identifies the quiz from the markers among all quizzes on the phone, not only the selected
one. All four corners must still agree, as `identifyTemplate` requires today, because a single misread
marker must not route a sheet to another quiz. Markers that disagree are refused as they are now.

If the ID is not a quiz on this phone, the sheet is refused and nothing is saved: "This quiz isn't on
this phone. It was deleted, or made on another phone."

### Finding the class

Let D be the quiz the sheet belongs to, and S the class selected for scanning. From Home, S is none.
From inside a quiz, the class picker stays and a class must be picked before scanning, as now; S is the
class picked at that moment, and changing it applies to later sheets. Apply the first rule that fits:

| # | Situation | Result |
|---|---|---|
| 1 | The ID is missing or unclear on the sheet | Never move by ID. Save unmatched in the fallback class (below), flagged as today |
| 2 | S uses D and the ID is in S | Save in S. If the ID is also in another class using D, the sheet stays in S with no question only when the names on the lists match (same words, ignoring case, accents, commas and order: "Reyes, Ana" is "Ana Reyes"). If any name differs, it is another child with the same ID: ask as in rule 4. Names with no letters or digits ("-") are never the same. This question has a third button, "All of this stack is [S]": it saves this sheet in S, and for the rest of this visit to the scanner rule 2 saves in S with no question whenever the ID is in S. It resets on leaving the scanner or changing the class. Choosing S, by either button, is never a class move |
| 3 | The ID is in exactly one class using D | Save there |
| 4 | The ID is in two or more classes using D | Ask which class |
| 5 | The ID is only in classes not using D | Ask: "Add [class] to quiz" or "Leave unmatched". If it is in several such classes, the first choice lists them |
| 6 | The ID is in no class | Save unmatched in the fallback class, as "Sheet not matched" |

**Fallback class:** S if S uses D; otherwise D's only class if it has exactly one; otherwise ask which
class, listing D's classes. If D has no classes, ask the teacher to choose a class, which is added to D.

### What counts as moved

Only scanning from inside a quiz can produce a moved sheet. From Home nothing was selected, so the card
shows the quiz and class each time.

| Sheet | Moved? | Card |
|---|---|---|
| From another quiz, student matched | Yes | Black "another quiz" band |
| From another quiz, not matched | Yes | Black "another quiz" band, plus "Sheet not matched" in the card |
| Same quiz, matched to a student in a class other than S | Yes | Black "another class" band |
| Same quiz, not matched, saved in a fallback class | No | The existing not-matched card, naming the class |

So the teacher is always told when a sheet leaves the selected quiz, and an unmatched sheet is never
presented as a clean move. An open flag on a moved sheet still shows in the destination's "to check" count.

The marker for a moved sheet is stored on the sheet, so it survives restarts and backups. It needs a
database upgrade that keeps all existing data, in one transaction like earlier upgrades.

### Duplicates

The existing "Already scanned: keep or replace" check runs against the destination quiz and class.

## 2. Scanner behaviour

Boards: `ScanAny`, `ScanMovedQuiz`, `ScanMovedClass`, `ScanAsks`, `MovedSheets`, and the "Moved here"
tag on Results.

- The centre Scan button (new, see part 1) opens the any-quiz scanner. Starting from inside a quiz stays too.
- With no quizzes on the phone, the Scan button says to make a quiz first.
- Moved cards use the black band and stay about 4 seconds (clean about 1.5 s, needs a check about 3 s,
  as now). A moved sheet has its own sound and vibration, different from "saved" and "needs check".
  Sound and vibration respect the existing Settings switches.
- A moved card needs no tap, and scanning continues.
- The selected quiz's "32 / 40" count does not change for a moved sheet.
- "Ask" cards pause scanning until answered, and the phone buzzes twice. Answering resumes scanning.
  Every ask card has a close button meaning "set aside". The sheet is then **not saved**, and scanning
  resumes. Leaving the scanner or losing the app with a card open has the same result: nothing is saved
  until the teacher answers, and the paper can be scanned again.
- Answers can chain. "Leave unmatched" goes to the fallback class, which may ask which class. "Add [class]
  to quiz" links the class for good, so later sheets from that class follow rule 3 with no question.
- A sheet saved to a quiz with no answer key shows "Saved to [quiz], no score yet". Scanning without a
  key is already allowed, and the score stays empty until the key is added.
- "N moved" appears in the scanner after the first moved sheet and opens the Moved sheets screen. It covers
  the scanner screen's current visit only: it is kept in memory, resets when the teacher leaves the scanner,
  and a removed sheet drops out. The row in the destination quiz's Results shows "Moved here" permanently.
- **Remove scan** deletes the sheet, its score and its photo after a confirmation, then the paper can be
  scanned again. This is the only undo. A sheet can't be moved back, because it was printed for its quiz.

The problem cards from part 1 apply to the destination quiz and class. Rule 6 shows the Unknown ID card, and
its wording must not imply the teacher has to find the class, since the app already looked in every class.

## 3. Importing a class list

Boards: `ImportGuide`, `ImportCheck`. The buttons on New class and Edit class become "Import Excel" and
open the guide, which explains what the list needs and offers "Choose Excel file" and "Get a blank
template". The template is an `.xlsx` with the headings Student ID, Last name, First name.

**Files:**
- `.xlsx` and `.csv` are read. Reading a teacher's own Excel file is new: the app only reads its own
  backup today. `archive` is already a dependency and `xml` is already in the lockfile, so no new package
  from outside the current tree is expected.
- An old `.xls`, or a password-protected, damaged or too-large file, gets a clear message and imports
  nothing. Treat the file as untrusted. Reading a class list limits the file to 15 MB and 20,000 rows, for
  both Excel and CSV, and the file is read off the UI thread; backup extraction allows far more (2 GB), because
  that file is the app's own and is not read into memory in one piece. A class list is a few hundred rows.

**Check screen:**
- With several Excel tabs, the teacher picks one. Hidden tabs aren't offered.
- Title rows above the table are common, so the app finds the heading row itself.
- The app guesses the columns from headings and contents (ID or LRN first; No., Num or Number only if neither is found,
  and then not a column that just counts rows 1, 2, 3), and the teacher can change any guess. The name
  is either one column or separate last and first columns; middle names are out of scope unless they are
  in the chosen columns.
- The Name, Last name and First name choices are always shown, so headings the app doesn't know can be set by hand.
- A preview shows names as the app displays them ("Dela Cruz, Juan").
- Rows left out are listed with their row number and reason, using the existing problem rules: no ID, ID
  not digits, no name, duplicate ID (row, ID and "used more than once"). The button says how many students will be added.
- Nothing is saved until the teacher taps the button.

**IDs read from Excel:** a number cell is read as its whole-number value, never in scientific notation.
Leading zeros lost in Excel can't be recovered, so if IDs in the column have different lengths the check
screen warns about it.

**Any numbering scheme:** IDs are digits only because the sheet has bubbles, and their length is set per quiz. The app assumes
no numbering scheme: school-wide IDs (such as the LRN) and numbers that restart in each class both work. The guide says so, and
the check screen notes, without blocking, when some IDs are also in another class: "N of these IDs are also in [class]. That's
fine. When a quiz has both classes, the app asks which class if the names differ."

**ID length:** ID digits belong to each quiz, not to a class. If the list's IDs are longer than the
digits set for new quizzes, the check screen warns: "These IDs have 12 digits. Set quizzes for this class
to 12 digits, or they won't fit the sheet." A sheet has room for at most 12 digits, so for longer IDs the warning says
that instead ("These IDs have 13 digits. The answer sheet has room for at most 12, so they won't fit.") and does not
suggest setting quizzes.

## 4. Backup

Boards: `BackupSheet`, `BackupExcel`.

- Tapping "Back up to a file" opens a sheet asking School and Teacher, both optional. They are remembered
  for next time and aren't required to save.
- The file stays `.xlsx` with the tabs Read me, Classes, Students, Quizzes, Scores, and the stored database
  inside. Restore is unchanged.
- Each readable tab gets a title, School, Teacher and date saved at the top, a dark bold heading row that
  stays in view when scrolling, sensible column widths and light banding.
- Scores has the columns Class, Last name, First name, Student ID, Quiz, Quiz date, Score, Out of, Percent,
  Result. Result is Passed, Below pass mark, Not scanned or To check, using each quiz's own pass mark.
  A sheet with anything still to check, or a quiz with no key, shows no score.
- Scores has one row for each student on each class list using each quiz, including students with no sheet
  yet, plus one row for each unmatched sheet. A student on two lists gets a row per list. A quiz with no
  classes and no sheets has no rows.
- The sheet warns: "Keep this file as it is. To restore your data later, use the file exactly as the app
  made it. To edit or print, save a copy first." This wording stays whatever the Excel check below finds.
- Restoring a file with no stored database (for example, re-saved by Excel) must say so clearly and change
  nothing. Check the existing message covers this.

## Known limits

- Folded or torn sheet of the same quiz, and old consecutive quiz numbers: see ADR-0001.
- With numbers that restart in each class, a stray sheet from a class that is not on the quiz can match the same number in
  the selected class, and is saved there with a clean card, because the sheet does not record its class. The name compare
  only looks at classes on the quiz. Rule 5 and its question cannot see it.

## Must be checked by hand

Automated tests can't cover these, and they aren't done until the owner has tried them:

1. A real printed stack mixing two quizzes and two classes, scanned from Home and from inside a quiz, on
   the phone. Every sheet lands correctly, with 0 silent errors. Include a sheet folded or torn so only
   its top shows, lying on another student's sheet of the same quiz: the app can't tell this from one
   sheet (the ids are the same), so note what happens. It is a known limit, see ADR-0001.
2. A backup opened in real Excel or Google Sheets for layout, then saved there and tried with Restore. This
   machine has no spreadsheet program.
3. A real teacher's class list file, imported.
4. The moved sound and vibration on the phone.

## Left to the builder

File structure, how moved sheets are marked in the database, caching quiz templates between scans, the exact
moved signal pattern, and how columns are guessed, provided the check screen lets the teacher correct it.
Sample IDs and names on the boards are examples only.

## Calls made without the owner's explicit say

- Hidden scores are on by default, including after an upgrade, and Results has a per-visit Show button.
- Class-wide numbers stay visible on Results.
- Removal is a marker that keeps scores, with a "Removed" tag, and re-adding an ID restores the student.
- A sheet is saved only once its quiz and class are known and any duplicate question is answered.
- Pick student covers every class using the quiz and can move the sheet.
- The rules for removed students: counts, backup rows, returning IDs and blocked ID edits.
- "Set aside" on the No student ID card becomes "Leave unmatched".
- Parts 1 and 2 ship together on one branch.
- App-only warnings, empty states and tips stay, and the boards get updated.

- Rule 2: a student on two lists stays in the selected class with no question, but only when the names on the lists match. The same ID with another name is two children, so the scanner asks which class (rule 4's question). Decided by the coordinator after the final review: IDs are unique only within a class, and roll numbers repeat. "All of this stack is [S]" on that question (owner's addition) stops the repeats for a stack that is all one class.
- Rule 1 and the fallback class.
- The moved table: a not-matched sheet from another quiz counts as moved; one that only went to a fallback
  class doesn't.
- The close button on ask cards, which leaves the sheet unsaved, and on the Scan asks board.
- "N moved" lasts one visit to the scanner.
- Scores has a row for every student, including those not scanned yet.
- Remove scan asks for a confirmation.
- School and Teacher are remembered and optional.
- The extra Result values To check and Not scanned.
- The ID length and mixed-length warnings on the check screen.
