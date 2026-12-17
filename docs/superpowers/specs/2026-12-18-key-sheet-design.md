# A printed key sheet

Approved by the owner on 2026-12-18 (look: artifact "Key sheet: design"). This is the spec and the plan. Sets (Set A, B, C)
come next and print their letter on it.

1. **The sheet** is the quiz's own answer sheet with another top: "KEY SHEET" on the Name line, two lines under it ("For
   the teacher. Shade the right answers, then scan this in Answer key." / "No name or ID needed. Keep it away from
   students."), no Student ID, no marking legend, no teacher's note. Every question bubble stays where it is, at every
   length, paper and number per page. 2 per page prints two, as the answer sheet does.
2. **Class**, top right: one class prints as on the answer sheet; several print "All 5 classes", as one key serves them
   all; none prints nothing.
3. **Answer key, Scan key sheet** opens a small sheet: "Print it, shade the right answers, then scan it. A normal answer
   sheet of this quiz works too." with Print key sheet and Scan key sheet. Same where the quiz has no key yet.
4. **New quiz, Scan a key sheet** prints the answer sheets as before; the key sheet is printed from the Answer key.
5. Printing a key sheet locks the quiz's layout as printing answer sheets does, and asks the same when cancelled: a key
   sheet of an older layout would be read wrong. The quiz then counts as printed everywhere, also when only its key sheet
   was: Home says "Not started", not "Not printed". Telling them apart needs a database column; left for Sets, which
   changes the database anyway.
6. **In the regular scanner** a key sheet is never saved as a student's: "This is a key sheet. It was not saved as a
   student's sheet." with Use it as the answer key, which opens the Answer key with the letters read, to check and save.

## How the engine knows it

Two signs, both needed (`fit_sheet`):

- a 4.5 mm solid black square starts the Name line, before "KEY SHEET", alone on clean paper (`key_square`: nine tenths of
  a 3 mm window near its place are as dark as the corner squares' ink, and the paper 2.8 to 3.6 mm from its middle is
  not dark). A name in thick marker can be as solid, but its next stroke is there;
- the Student ID outlines are not there: the page fit fails with them, or they are under 0.4 of the sheet's others. Glare
  or a slip of paper can hide a student's outlines too, so this sign alone is not enough (review, 2026-12-18).

It then reads the template without its Student ID block. A key sheet whose square is missed (a hidden or blurred corner of
the line) is refused as "doesn't line up" in every trial, not read as a student's. scan.py first, the Dart port held to it
(ADR-0002). A sheet without the square takes the same path as before.

**Set aside:** a grey watermark and a black bar (owner: too big, wastes ink); a second template id per quiz (uses up ids).

## Tasks (test first)

1. `scan.py` `without_id`, `key_square`, `fit_sheet`, in `scan` and `preview_gate`; `ScanResult.key_sheet`. Tests: full and half page,
   a student sheet, a solid-looking name.
2. Dart port; `Template.withoutStudentId`; `ScanOutcome.keySheet`.
3. `sheetPdf(keySheet: true)`; the printed PDF read back by the phone engine at 10, 50 and 100 items, 2 per page, 12-digit IDs.
4. `printQuiz(keySheet: true)`, the Scan a key sheet sheet, the scanner's card, `KeyScreen(scanned:)`.
5. Goldens, CHANGELOG, GLOSSARY.
