# Phase 3: Typed answers and typed scores (design)

Owner, 2026-12-05 (roadmap) and 2026-12-11. Reviewed by a builder check; its questions are answered below.

## Why
Some students have no scannable sheet but do have a result: they wrote their answers on other paper, the sheet was
torn or lost, or they took the quiz orally or as a make-up. Today the teacher can only mark them Excused or Exempt,
so a real score never reaches Results, the gradebook or the report card.

## What the teacher can do
For a student with no sheet on a quiz, two ways (owner: both are needed):

1. **Type the answers.** The teacher taps each answer on the same bubble grid the app uses to fix flagged answers. The
   app grades it with the key like any sheet. It counts in item analysis.
2. **Type a score.** The teacher types the total only, e.g. `18` out of `20`. It does not count in item analysis.

Both show **✎ Typed** wherever the score appears: Results, the Students tab, the student's sheet screen, the
gradebook (on screen, `Gradebook.xlsx` and Export gradebook), and the report card.

```
Results › Ana Cruz  (no sheet)
  Mark excused · Mark exempt · Type answers · Type a score
        ▼ Type a score
  Score: [ 18 ] / 20     Reason (optional): Lost sheet · Oral or make-up · Other
  [ Save ]
        ▼
  Ana Cruz   18/20  90%  Passed  ✎ Typed
```

## Rules
- **Typed results are sheets with no photo.** Both ways save a sheet marked typed, with the time it was saved:
  - **typed answers**: the answers the teacher entered;
  - **typed score**: no answers, and the number in `typed_score`.

  Being sheets, they are tries. Grading, retakes, the gradebook, exports, the report card and the backup need no second
  path.
- **Typed answers.**
  - They are always matched to a student and never flagged: every answer is settled when saved.
  - A blank answer counts as blank (wrong), as on paper.
  - With no key yet, the answers can still be typed; they are graded when the key is set.
  - The grid covers every question the printed sheet has, because it is the sheet's own bubble layout.
  - Editing the answers regrades the same sheet and never makes a new try.
- **Typed score.**
  - The value goes from 0 to the quiz's out-of, in steps of the smallest item weight (whole numbers on a
    1-point-per-item quiz). (Ruling after review: the step is the greatest common divisor of the item weights; with a
    partial-credit rule in the key, any value to 2 decimals.)
  - Passed or Below comes from the quiz's pass mark.
  - It counts in class averages and the score spread. Item analysis skips sheets with no answers.
  - It needs the key, because the out-of comes from it. With no key, Type a score says "Set the answer key first".
  - If the key later lowers the out-of below a typed score, the cell is shown as To check: "Typed score is above the
    new total".
- **A real sheet is never hidden.** Whenever a scanned sheet would be put on a student who has a typed result on the
  same quiz, the app asks: "Ana has a typed score (18/20). Keep the scan · Keep the typed score".
  - It asks on every route that attaches a sheet to a student:
    - the scan card, one card per sheet in a batch;
    - matching an unmatched sheet to a student, at the moment of matching;
    - moving a sheet to another student or quiz.
  - Keep the scan deletes the typed result and saves the scan.
  - Keep the typed does not attach the scan. An unmatched sheet stays unmatched. A fresh scan is not saved, and the
    paper stays with the teacher.
  - This replaces the "already scanned" choice for this case, and it is never a retake try.
  - Across different quizzes (an original and its retake quiz), the usual tries apply.
  - A restore replaces the whole database and asks nothing.
- **Excused and Exempt stay marks.** Saving a typed result deletes an Excused or Exempt mark for that student on that
  quiz, after a confirm: "Ana is marked Excused. Replace it with the typed score?"
- **Editing and deleting.**
  - Typed answers open on the student's sheet screen, with an Edit answers action.
  - A typed score is tapped to change or remove.
  - Deleting returns the student to Not scanned or Missed.
  - A typed sheet can't be moved to another student: delete it and type it again.
- **Counts.** A student with a typed result counts as having a result, not "Not scanned". Scan counters ("12 sheets
  scanned") count scanned sheets only.
- **Reason** is optional for both ways: Lost sheet, Oral or make-up, or Other. It is shown small next to ✎ Typed in the
  app and on the report card. It is not in Excel.
- **Excel stays numeric.**
  - Gradebook cells keep plain numbers, so teachers can paste them. Each tab lists the typed cells in a note under the
    table: "✎ Typed: Ana Cruz (Quiz 3), Ben Reyes (Quiz 4)". This covers Export gradebook, the folder `Gradebook.xlsx`
    and the backup's readable tabs.
  - The per-quiz CSV export adds a `Typed` column, `yes` or empty, for both ways.
  - Typed results get the usual result words, Passed and Below.
- **Retake quizzes.** Both ways work on a retake quiz too. Each typed result is a try with its own time, and the retake
  rule picks among tries as usual.

## Data
- Schema 10. `Sheets` gains three columns:
  - `typed` (bool, default false);
  - `typed_score` (real, nullable, set only for a typed score);
  - `typed_reason` (text, nullable).
- `Marks` is unchanged.
- The migration from 9 keeps every row. The backup carries the new columns, because the database is the backup.
- Code that counts "sheets scanned", or reads photos, name crops or flags, must treat typed sheets as described above.

## Approaches
- **Chosen (owner): typed results are sheets with no photo.** This reuses grading, tries, item analysis, the gradebook,
  exports and the backup, at the cost of three columns on sheets.
  - The first draft made a typed score a mark. The builder check showed that retakes need a time and a try, so it
    became a sheet too.
- Rejected: a separate table for typed results. It would repeat grading, item analysis and the gradebook, which means
  double the code and a second place to get wrong.

## Calls I made (Claude), for the owner to check
- A typed score is a sheet, not a mark, so retakes work.
- Typing a score needs the answer key.
- The keep-which question also appears when matching or moving a sheet, not only when scanning.
- A typed sheet can't be moved to another student.
- Reason is optional and is left out of Excel.

## Non-goals
- No typed results for students who are not on the class list.
- No bulk typing for a whole class: this is for the few students without a sheet.
- No photo of the other paper. Typed means the teacher vouches for it.

## Anti-goals
- A typed result that hides or silently replaces a real sheet.
- A typed result that looks the same as a scanned one anywhere.
- An Excel cell that stops being a number.

## Left to the builder
- Where the actions sit (a row menu or a sheet) on Results and the Students tab, following the existing Mark excused
  flow.
- Reusing the check screen's bubble grid widget for all questions.
- The wording of small labels, in the app's short style.
- The website issue for the new feature and the goldens touched.
