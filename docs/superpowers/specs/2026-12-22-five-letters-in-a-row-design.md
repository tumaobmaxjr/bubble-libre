# Five letters in a row on the answer key (1.2.1)

Status: approved by the owner on 2026-12-22. A bug fix, with its plan below.

## The problem

On the answer key, a question with the choices A to E shows its letters in a column, so one question takes about 300 px instead
of 55 and a long key is slow to fill in. Choosing and scoring are right. It is in 1.1.0 and 1.2.0, and it was found while the
Play video was recorded.

**Cause:** `_LetterPill`'s `Container` has an `alignment`, which makes it take all the width it is offered. In the row used for
up to four letters the width is unbounded, so the pill stays small. Five letters go to the branch with a `Wrap`, which offers the full
width, so each pill fills a line of its own. The test for five letters checked which letters are there, not where.

## What changes

- The letters of a question stand side by side, with five letters too, for choose-one and select-all.
- The points button stays on the same line when it fits: from 360 dp, with any points. Its width is fixed (48 dp, times the text
  size), so the row and the open menu stay still while "+" is tapped. If it does not fit (large text, "9 of 32 right"), it goes under the letters, at the right edge as before.
- For five letters only, the space between the circles and beside the question number is a little smaller. Each circle keeps its
  48 dp to tap.

Questions with two to four letters, ranking and number questions look the same as before at the normal text size. With larger text
(from about 1.06 at 360 dp) A to D had the same bug, so those rows get the same fix.

## Approaches

1. **Only remove the `alignment`.** The letters are in a row, but the points button still takes a line of its own: 103 px a question.
2. **Also let the points button share the line when it fits (chosen).** 55 px a question, as with A to D.
3. **Smaller circles.** Rejected: under 48 dp they are hard to tap.

## Plan

Files: `app/lib/screens/key_screen.dart`, `app/test/screens/key_screen_test.dart`, `app/pubspec.yaml`, the changelog.

1. Failing tests first, in `key_screen_test.dart`:
   - five letters at 360 wide, choose-one and select-all: all five centres have the same `dy`, and `dx` grows by at least 48;
   - the points button's centre has that same `dy` with 0.5, 1 and 2 points at 360, and "+" stays where it is while tapped;
   - four letters at 360 and text scale 1.15 are in one row with their points;
   - at 320 wide, and at text scale 2, there is no overflow, and `expectGuidelines` passes;
   - a row of four letters keeps its place (A at x 82, 55 high).
2. The fix: no `alignment` on the pill (a `Center` with width and height factor 1 inside); letters outside the one-line branch go in a
   `Wrap` with the note and the points button; for five letters pill spacing 0 and gap 0, so Q20 and Q40 with "2 pt" fit at 360
   too (measured: a gap of 2 sent only those under). `_LastAtEnd` is that `Wrap` with the points kept at the right edge.
3. Look at the pictures at 320, 360, 390 and 411, light and dark, and add one golden of the key with A to E.
4. Version 1.2.1 and its changelog line: "On the answer key, the letters A to E are side by side again."
5. The full app suite once, one Opus review, then the owner's phone test. Merge, push and release only after their OK, with the
   Google Play branch, so the first upload to Play is 1.2.1. When it is on `main`, an issue in the website's repo.

No change to the database, the sheets, the scanner or the scores, so the engine's gate is not run.
