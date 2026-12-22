# Sets: Set A to D

Look approved by the owner on 2026-12-18 (artifact "Sets A to D: design"; tabs: choice B, an asterisk). Spec and plan.
Builds on the key sheet (2026-12-18).

Changed since: the Sets choice is under Paper on the form, and the preview has a tab for each set
([2026-12-22](2026-12-22-quiz-form-and-scan-score-design.md)). Hard questions is now called Item analysis
([2026-12-18](2026-12-18-item-analysis-design.md)).

## What the teacher gets

1. **New and Edit quiz:** a card, **Sets: 1 | 2 | 3 | 4**, after the sections. 1 at first; with 1, nothing else in the app
   changes or mentions sets.
2. Every set has the same questions, choices, points and ways to score a section. Only the right answers differ, and the
   points or way to score one question, which the answer key sets. No shuffling: teachers write their test papers first.
3. **Answer key:** slim underlined tabs, Set A | Set B | Set C. A set with no key has a red asterisk, and "* needs a key"
   shows under the quiz's name while one does. A screen reader says "Set C, needs a key". Save key saves every tab.
4. **Print:** one PDF, one page per set, "SET B" at the right of the Name line, on answer sheets and key sheets. 2 per page:
   each page is one set; key sheets put two sets on a page. Printing needs no key.
5. **Scan:** nothing to pick, nothing to shade. The corner squares name the set. Key sheets: "Set A read. Now scan Set B."
   until each set has been read; any order; the teacher can stop at any time.
6. **Results:** one list, with a small "Set B" tag beside the ID of a scanned sheet. A sheet whose set has no key is saved
   and waits for it, as on a quiz with no key. The student's sheet shows its set and the key of that set.
7. **Hard questions:** the same slim tabs; each set on its own. The quiz screen's and the class dashboard's one-line finding
   names the set.
8. **Typed answers** ask for the set, Set A picked. A typed score asks only when the sets' totals differ or Set A has no
   key: its percent would be of the wrong total (review, 2026-12-18).
9. **Quiz screen:** "Key: 1 of 3 sets" until all have one.
10. **After printing:** sets can be added (what was printed is Set A, though its paper does not say so). A set with a sheet
    cannot be removed; one without can, with a warning when the quiz was printed. A change that makes a copy copies the sets
    and, where the key is kept, their keys.
11. **Retakes:** any set; it counts as the student's next try.
12. Totals may differ when a set's key changes a question's points. A percent is always of the sheet's own total; where one
    total stands for the quiz (gradebook, report), it shows only if every set agrees.

## How it is stored (schema 11)

- A set's layout is the quiz's, with another id on its corner squares, so no template is stored twice:
  **`QuizSets(id = template id, quizId, letter 'B'..'D', keyJson)`**. Set A is the quiz's own row and key. Old quizzes have no
  rows and need no change.
- **`Sheets.setLetter`**, null for Set A and for quizzes with one set.
- **`Quizzes.keySheetAt`**: a key sheet was printed. It locks the layout as `printedAt` does, but the quiz still says "Not
  printed" (review of the key sheet, finding 2).
- Set ids come from `nextTemplateId`: unused, sharing no high or low value with any other sheet, so half of Set A over half of
  Set B is refused. A removed set's id is never used again.
- `QuizKeys` (quiz, its sets): the key for a sheet's letter. Every grade goes through it; nothing reads `quiz.keyJson` to
  grade a sheet. A letter with no set row grades as "no key", never with Set A's.

**Set aside:** a set as its own quiz row linked like a retake: Home, classes, marks, gradebook and backup would each have to
fold them together again, and one forgotten place shows a quiz four times. A set bubble on the sheet: students forget it.

## Order (each step: failing tests, code, commit)

1. **Data:** schema 11 with its migration and backup check; `QuizSets`, ids, delete, duplicate; `QuizKeys`; `sheetViews`,
   tries, report, gradebook, backup workbook. Tests: migration from 10 with data; a Set B sheet grades with key B; a set with
   no key waits; mixed sets in one class; a backup round trip; restoring an old backup.
2. **Print and scan:** the set on the sheet; the PDF of all sets; `allTemplates`; `ScanFlow` finds quiz and letter. Tests: Set B's
   printed sheet read back as Set B; halves of two sets refused; the key sheets two sets to a page.
3. **Answer key:** tabs, all keys saved, scanning one key sheet after another; the scanner's Use it as the answer key opens the set.
4. **New and Edit quiz:** the Sets card; adding after printing; removing; copies and retakes.
5. **Results, student's sheet, Hard questions, quiz screen, dashboard, typed answers, exports.**
6. Docs (ADR-0011 "Sets share the quiz's layout", GLOSSARY, CHANGELOG), full suites, review, phone test, canvas.
