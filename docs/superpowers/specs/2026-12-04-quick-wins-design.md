# Quick wins before release: design

Source: the release review of 2026-12-04, items 1.2 (step 1), 1.3, 1.5, 2.2 and 4.1, with the owner's decisions.
Boards: `2026-12-04-quick-wins/*.dc.html`. They use the same tokens, type and components as
`2026-11-06-scan-anywhere/` and `2026-12-02-retakes/`.

**No new colour.** The ID problem uses the existing `FormError` (ink, bold, error icon), as the count error does. The backup card and the first-run steps use
`soft`, with `ink` buttons. A Missed score of 0 uses `red`, like any score below pass. The scan hint keeps to the camera's
own dark colours in both themes. Dark boards are included for every screen that gains a new element on `paper`.
Every tap target is 48 or more.

## Boards

| Board | Shows |
|---|---|
| `NewQuizIdDigits` / `NewQuizIdDigitsDark` | New quiz. Grade 8 Rizal is ticked and the digits rise to 12. Then the teacher lowers them to 6: the problem line, Create and print off, and the footer error. More options is open with the stepper inside |
| `NewQuizNoClass` | New quiz with no class: no class lists yet, and class lists but none ticked |
| `ScanHint` | The camera after a photo: the Saved card, then "Got it. Lift the phone away…", then "Ready for the next sheet". Camera only, so one board covers both themes |
| `SettingsBackup` / `SettingsBackupDark` | Settings > Your data: last backup never, 3 days ago, and 12 days ago with sheets since |
| `HomeBackupCard` / `HomeBackupCardDark` | Home with the backup card under the in-progress card, and the "never" wording |
| `HomeFirstRun` / `HomeFirstRunDark` | Empty Home with the three steps: nothing done, then step 1 done |
| `MissedZero` / `MissedZeroDark` | "Missed counts as 0" on the student summary, the Students tab cell and legend, the Results strip, and the dashboard quiz row |

## 1. ID digits follow the class (review 1.3)

### Decisions

1. **Ticking a class raises the digits.** On New quiz, and on Edit quiz while no sheet is out, ticking a class sets
   Student ID digits to the longest ID in the ticked classes, if that is more than now. Digits never drop by
   themselves. Unticking leaves them as they are, and the teacher can lower them.
2. **"Longest ID"** is the longest `studentId` text of the class's students who are still on the list
   (`removedAt == null`). IDs are stored as text, so leading zeros count: `004217` is 6. A class whose IDs have mixed
   lengths (Excel dropped some zeros) uses its longest; the shorter ones still match, as they do today.
3. **Going below that shows a problem and blocks.** If the digits are lower than the longest ID in a ticked class,
   a `FormError` line shows right under the Classes box. The footer summary shows the same `FormError`, as it
   does today for a count error. **Create and print** and **Save draft** are both off. The fix is one tap: the line has
   a text button, **Use {N} digits**.
4. **The stepper moves into More options.** It becomes the first row inside More options, above Date. When More options
   is closed, its summary line names the digits: `No date · 6 ID digits`, or `Nov 18 · 12 ID digits`. The problem line
   sits under Classes, not inside More options, so it can be seen with More options closed.
5. **A short note after a raise.** When ticking a class raised the digits, a muted line shows under the Classes box:
   `ID digits set to 12 to fit Grade 8 Rizal.` It goes away on the next change to classes or digits.
6. **Edit quiz with sheets out** (digits locked): ticking a class with longer IDs cannot raise them. The problem line says
   so, and **Save** is off until the class is unticked. Nothing is reprinted.
   A class that was **already on the quiz** (for example, a longer ID was imported later) shows the same line but does
   not block **Save**: blocking would lock the whole quiz. If a newly ticked class is also too long, the line names
   only the new ones, and Save is off.
   When the save will make a new copy (a layout change), nothing is locked yet: every ticked class that is too long
   blocks, as on a quiz with no sheet out, and **Use {N} digits** gives the copy the columns.
7. **IDs longer than 12** (the sheet's most): the line says the sheet can't hold them. Raising stops at 12 and the
   quiz is blocked until that class is unticked or its IDs are fixed.
8. **A quiz no longer fits** after a raise (12 columns take room): the existing count error shows, as for any change.
   Nothing new.

### Copy

| Where | String |
|---|---|
| Problem line, one class | `IDs in {Grade 8 Rizal} have {12} digits. This sheet holds {6}.` + button `Use {12} digits` |
| Problem line, two or more classes | `IDs in {Grade 8 Rizal} and {Grade 8 Narra} have up to {12} digits. This sheet holds {6}.` (three or more: `{A}, {B} and {C}`) |
| Problem line, Edit quiz locked | `IDs in {Grade 8 Rizal} have {12} digits. The printed sheets hold {6}, so this class can't use this quiz. Make a new quiz for it.` (no button) |
| Problem line, over 12 | `IDs in {Grade 8 Rizal} have {14} digits. An answer sheet holds at most 12. Shorten them in the class list.` (no button) |
| Raised note (muted) | `ID digits set to {12} to fit {Grade 8 Rizal}.` |
| More options closed | `{No date | Nov 18} · {6} ID digits` |
| Stepper (unchanged words) | `Student ID digits` / `Columns on the answer sheet`, locked `Locked: sheets are out there` |
| Screen reader, problem | the line's text, then `Use {12} digits, button` |

### Edge cases

- **Mixed ID lengths in one class:** uses the longest. A class of `4217` and `004218` asks for 6.
- **A quiz shared by several classes:** uses the longest across all ticked classes. The problem line names every
  class that is too long.
- **A class with no students yet:** it asks for nothing (longest 0). When students are added later, Import already
  warns: "Set quizzes for this class to 12 digits".
- **Removed students** don't count: a long ID that left the class doesn't force 12 columns.
- **Retake quiz prefill:** it copies the original's digits, then the same rule applies.
- **A class deleted while the form is open:** it drops out of the check, as it drops out of the summary today.

## 2. Stack scanning hint (review 1.2, step 1 only)

Step 2 (re-arm when the sheet's content changes) waits for a real stack video, so it is not designed here.

### Decisions

1. **After a photo the hint says what to do.** The gate's "taken" text becomes
   `Got it. Lift the phone away, then show the next sheet.` It shows once the Saved card's 1.5 s are over (or at once
   after a manual shutter shot). It stays while the gate is not armed, which covers the time the teacher slides the
   top sheet off with the phone still over the stack.
2. **"Ready" is its own state.** When the gate re-arms (no corner square for 5 frames, 2.5 s), the hint becomes
   `Ready for the next sheet` until a corner square is seen. Then the usual hints take over (`Hold still`, and so on).
   It shows only after a photo in this session. Before the first photo, the pill keeps
   `Show all four corner squares` / `Hold the phone over the sheet`.
3. **The look tells the states apart, not only the words.** The waiting pill is the existing dark pill
   (`black54`, white text) with an up-arrow glyph ("lift"). The ready pill is filled `paper` with `ink` text and a
   check glyph. It is the only light pill on the camera, so it can be seen out of the corner of the eye. Both are
   camera colours, the same in light and dark themes.
4. **Screen readers hear "Ready".** Only the ready pill is a live region: announcing every hint would chatter.
5. **No countdown and no sound.** The re-arm takes 2.5 s at most. A countdown would add a number to watch, and the
   ready pill already answers "can I show the next one?".

### Copy

| Where | String |
|---|---|
| Gate, after a photo (`CaptureGate._taken`) | `Got it. Lift the phone away, then show the next sheet.` |
| Gate, re-armed (new `CaptureGate.ready`) | `Ready for the next sheet` |
| Screen reader, ready | `Ready for the next sheet` (live region) |

### Rules

- The gate's firing logic does not change. Only the hint text changes, plus one new hint value while armed after a
  photo with no marker in view. The gate's fixture tests (0 silent errors) must pass unchanged.
- A refused photo re-arms at once (`rearm`). The hint is then the usual one for the frame, not "Ready", because the
  same sheet is still in view.
- `Cut the sheet in half first` and `Show one sheet at a time` still win over both new hints.

## 3. Backup reminder (review 2.2)

### Decisions

1. **The date is saved when a backup is handed off.** After `writeBackupXlsx` and the share sheet, the app saves the
   time in the pref `last_backup_at` (ISO 8601) when the share result is `success` or `unavailable` (the phone can't
   tell). On `dismissed`, or on any error, the date stays as it was.
2. **Settings shows it.** The **Back up to a file** row gets a second line. See the copy below.
3. **Home shows one calm card** when all of these are true:
   - at least one sheet was saved after `last_backup_at` (any sheet, if there was never a backup);
   - `last_backup_at` is more than 7 days ago, or there was never a backup;
   - the card was not closed in the last 7 days (pref `backup_card_closed_at`).
   It sits under the in-progress card, above Coming up, and is never shown during a search. It is not a dialog and
   it blocks nothing. Because only scanning adds sheets, it first shows when the teacher comes back to Home after
   scanning.
4. **The card's button runs the same backup as Settings:** the same sheet that asks for school and teacher, then the
   share sheet. The Settings code moves into one shared function, so both places behave the same. A backup that is
   saved hides the card at once, because there are no sheets since.
5. **Not now** closes the card for 7 days. It comes back after that only if the conditions still hold.
6. **After a restore,** `last_backup_at` is set to the time of the restore, and `backup_card_closed_at` is cleared.
   Everything on the phone then came from a file, so nothing is at risk. The restored database's own prefs are
   overwritten for these two keys.

### Copy

| Where | String |
|---|---|
| Settings row, line 2 | `Last backup: never` · `Last backup: today` · `Last backup: yesterday` · `Last backup: {N} days ago` |
| Settings row, line 2, over 7 days with sheets since | `Last backup: {12} days ago · {85} sheets since` (`1 sheet since`) |
| Home card title | `Back up this week's scores` |
| Home card body | `Your last backup was {12} days ago. {85} sheets were scanned since. A backup file keeps them if this phone is lost.` |
| Home card body, never | `You haven't made a backup yet. A backup file keeps your {85} scanned sheets if this phone is lost.` |
| Home card buttons | `Back up now` (filled) · `Not now` (text) |
| Screen reader, card | `Back up this week's scores. {body}` |
| Share dismissed (snack bar) | `The backup wasn't shared, so it isn't counted. Try again when you're ready.` |
| Backup fails (unchanged) | `Could not make the backup. Try again.` |

Days are counted in calendar days on the phone's clock. A `last_backup_at` in the future (the clock was changed) reads
as `today`.

### Edge cases

- **A backup that fails,** or a share sheet closed without sending, keeps the old date and the card. The snack bar
  says why.
- **A teacher upgrading from an older version** has no `last_backup_at`, even if they made backups before. Settings
  says `never`, and the card shows after their next scan. This is the owner's wording; see the questions at the end.
- **The reminder after a restore:** no card until new sheets are scanned and 7 days pass.
- **Sheets deleted after a backup** don't count as new. Sheets moved to another quiz keep their `createdAt` and don't
  count as new either.
- **Check edits** (a question checked after the backup) are not counted as new sheets. A known limit: the card is
  about new sheets.

## 4. First run (review 4.1)

### Decisions

1. **Home shows three numbered steps until the first sheet is saved.** On an empty Home they replace
   "No quizzes yet. Make one to print.". When quizzes exist but no sheet yet, the steps card sits at the top of Home,
   above Coming up. Once any sheet exists, the steps never show again. A restored backup with sheets never shows them.
2. **Each step is ticked when done.** Step 1 is done when a class with at least one student exists. Step 2 is done when
   any quiz exists. Step 3 is done when any sheet exists, and then the card is gone.
3. **One filled button: the next step's.** A done step shows a check in place of its number, its button goes, and its
   words turn muted. A later step's button is outlined until the steps before it are done. It still works, because a
   teacher may want to make a quiz before the class.
4. **Buttons:** step 1 opens New class (import or type). Step 2 opens New quiz. Step 3 opens Scan from Home, which
   asks for the quiz and class.
5. **New quiz says when sheets can't be matched.** With no class ticked, a soft note shows under the Classes box. It
   is not an error, and Create stays on: a quiz can be printed before the class exists.

### Copy

| Where | String |
|---|---|
| Steps card eyebrow | `Getting started` |
| Step 1 | `Add your class` / `Import from Excel or type names and IDs.` · button `Add class` |
| Step 2 | `Make a quiz` / `Pick the number of questions and print the answer sheet.` · button `New quiz` |
| Step 3 | `Print, then scan` / `Students fill in the sheet. Then scan the stack with this phone.` · button `Scan` |
| Done step, screen reader | `Step {1}, {Add your class}, done` |
| New quiz, no class lists at all | `Sheets can't be matched to students until you add a class.` + text button `Add a class` |
| New quiz, classes exist, none ticked | `Sheets can't be matched to students until you tick a class.` |

## 5. A Missed quiz counts as 0 (review 1.5)

### Decisions

1. **The rule.** A student with no sheet and no mark on a class's quiz is **Missed**. While that class's quiz is not
   Done, Missed is left out of every average, as today. Once it is **Done**, Missed counts as **0**. Excused and
   Exempt are always left out.
2. **"Done" is the dashboard's existing rule** (`ClassQuizSummary.done`). Nothing is left to check, nothing waits
   for a key, and either every student has a sheet or a mark, or a newer quiz has a sheet from the class. Read
   literally, "all scanned or marked" would never leave anyone Missed. So in practice a Missed 0 is exactly the
   student the dashboard already calls **absent**. One shared function decides it, and every screen calls it.
3. **Per class.** A quiz shared by several classes is Done class by class. A Missed student in a class that is Done
   counts as 0, while the same quiz in another class that is not Done yet doesn't.
4. **Every number.** A Missed 0 is in every average (the student's, the class average on the dashboard, the Average on
   Results) and counts as below pass: in "N of M passed" and in the Results score bands. The stacked bar keeps the
   absent students in their own segment, and its legend reads `{n} absent: counts as 0`.
4b. **Only students who were there.** A Missed 0 is only for a student who was on the class list when the class took
   the quiz: the time of the class's first own sheet on it, else the quiz's day. `Students.addedAt` (schema v8) is set
   when a student is first added; students from before v8, and a class's first roster, were there. A student removed and
   added again keeps it, and is away for quizzes taken from `leftAt` up to `backAt` (the last removal only). Anyone added later reads
   `Not on the list yet` (a dash) and is out of that quiz's numbers; a sheet of theirs counts as anyone's.
4c. **Newer quiz.** A quiz makes older ones Done only if the class has a sheet of its own on it that was not moved in.
5. **Where it shows.** The row shows `0/20` in red with `0% · Missed` under it. The note
   `Missed counts as 0. Mark Excused if there was a good reason.` shows wherever an average includes a Missed 0:
   - **Student summary:** the note replaces "A missed quiz has no score and is left out of the average." A Missed row
     that is not Done yet keeps `—` / `Missed`, with the note `A missed quiz counts as 0 once its class is Done.`
   - **Students tab:** the cell shows `0` in red, with `Missed` small under it. The legend adds `0 Missed: counts as 0`.
     The note shows under the legend when any cell is a Missed 0. With scores hidden, the cell stays `Missed`.
   - **Results:** a line under the Average/Passed/Check strip, shown when the Missing list has Missed students and the class
     is Done: `Missed counts as 0 in the average. Mark Excused if there was a good reason.`
   - **Dashboard, Quizzes tab:** the row's `Class average {N}%` gets ` · {2} absent count as 0`.
   - **Printed report card:** the row prints `0 / 20`, `0%`, `Missed` (bold, as today), and the average includes it.
     This needs no change in `app/lib/sheet/`: the row now has `right`, `total` and `percent` set. See the questions at
     the end for the note line.
   - **Excel backup, Scores tab:** Score `0`, Out of `{max}`, Percent `0`, Result `Missed`. Before Done the row stays
     `Not scanned`, with no score. The Read me line about results adds `Missed` (see the copy below).
   - **Home** shows no score or average, by design, so nothing changes there.
6. **A Missed student who is later scanned:** the sheet replaces the 0 at once. If that sheet needs a check, the
   class's quiz is not Done until it is checked. Meanwhile, the other Missed students are left out of the average, as
   before Done. This is correct (the numbers are not final), and the summary says so with the "once Done" note.
7. **Marking Excused later** takes the 0 out at once. Clearing the mark brings it back.
8. **A removed student** has no row on quizzes they didn't take, so they never get a 0. Removing a student changes
   the class's total, which can make a quiz Done, which can turn another student's Missed into 0. This is correct.
9. **A retake quiz** is never Done on its own, so it never makes a 0. A student who is Missed on the original but has a
   try on its retake quiz is not Missed: the try counts, as today.
10. **Old data:** nothing is stored. The 0 is worked out when shown, so older databases and backups open as they are. Their
    averages change. The release note says so.

### Copy

| Where | String |
|---|---|
| Summary / Results / Students note | `Missed counts as 0. Mark Excused if there was a good reason.` |
| Results line | `Missed counts as 0 in the average. Mark Excused if there was a good reason.` |
| Summary note, a Missed row not Done yet | `A missed quiz counts as 0 once its class is Done.` (replaces `A missed quiz has no score and is left out of the average.`) |
| Summary row, Missed 0 | big `0/20` (red), small `0% · Missed` (red) |
| Students cell | `0` (red, 16/800) over `Missed` (11, muted); screen reader `Missed, counts as 0` |
| Students legend | adds `0 Missed: counts as 0` |
| Dashboard quiz row | `Class average {68}% · {2} absent count as 0` (`1 absent counts as 0`) |
| Dashboard card legend, Done with zeros | `{2} absent: counts as 0`; screen reader `{2} absent, counted as 0` |
| Printed card average label | `Average` (was `Average of quizzes taken`) |
| Row of a student added after the quiz | `Not on the list yet` |
| Mark sheet row `Clear mark` | `Back to Missed: counts as 0 once the quiz is Done.` (was `Back to Missed: counts as missing again.`) |
| Excel Result | `Missed` (Done) · `Not scanned` (not Done) · `Not on the list yet` (added later) |
| Excel Read me, results line | `Result is Passed, Below pass mark, Missed, Not scanned, To check, Excused or Exempt, using each quiz's own pass mark. Missed means no sheet once the class's quiz is Done: it counts as 0. Not scanned means no sheet yet. Not on the list yet means the student was added after the class took the quiz: it is in none of that quiz's numbers. …` (the rest unchanged) |
| Release note | `Averages now count a missed quiz as 0 once the class's quiz is Done. Mark a student Excused or Exempt to leave it out. Averages from earlier quizzes may change.` |

## Questions for the owner

1. **"Done" for Missed = 0.** Read literally, "all scanned or marked" leaves nobody Missed. The design uses the
   dashboard's Done: a newer quiz with a sheet from the class makes the rest **absent**, and those count as 0. Is that
   right? Another way would be a "Finish this quiz" button on Results, but that is more work and not designed here.
2. **Passed counts.** Should a Missed 0 also count as "below pass" in "28 of 36 passed" and the Results bands? The
   design says no (averages only).
3. **Printed report card note.** The number and the row are right without touching `app/lib/sheet/`. Adding the
   "Missed counts as 0" line to the printed card needs a one-line text change in `report_card_pdf.dart`. Allow it?
4. **"Last backup: never" after an upgrade.** A teacher who made backups with an older version will see `never`.
   Keep `never`, or say `Last backup: not recorded yet` until the first backup with this version?
5. **The reminder before the first backup:** the card shows after the very first scan if there was never a backup.
   Fine, or wait until the oldest unsaved sheet is 7 days old?

## Owner's answers (2026-12-04)

1. **Done:** as designed. A newer quiz with a sheet from the class makes the rest absent, and those count as 0. No "Finish this quiz" button.
2. **Passed counts:** yes. A Missed 0 also counts as below pass in "N of M passed" and in the Results bands. This overrides the spec's "averages only".
3. **Printed report card:** allowed. Add the one "Missed counts as 0" line in `report_card_pdf.dart`; it is the only change to `app/lib/sheet/`. After review: the average's label there is also changed, to `Average`.
4. **After an upgrade:** show "Last backup: not recorded yet" until the first backup made with this version; "never" only on a fresh install with no data.
5. **First reminder:** waits until the oldest sheet not in a backup is 7 days old, even if there was never a backup.

### After review (2026-12-04)

6. **Late joiners:** a Missed 0 only for a student on the list when the class took the quiz (schema v8, `addedAt`).
7. **Bar and legend:** the absent segment stays; the legend says `{n} absent: counts as 0`. One word, "absent", on the dashboard row.
