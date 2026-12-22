# Quiz form, no answer key, and the score after a scan

Written on 2026-12-22, after the work: the owner approved each part in conversation, and no spec was made then. All of it is in
1.2.0. The plan is the list of commits at the end.

## 1. New quiz and Edit quiz

Why: the owner had to leave the form for Settings to change the paper, saw only Set A in the preview, and lost a form by
pressing Back.

1. **Paper** holds the paper size (A4 or Letter), sets and sheets per page, together on the form.
2. The next new quiz starts with the last paper picked. A quiz that was printed or scanned keeps its paper.
3. Paper size in Settings is now only for student summaries, printed answer keys and item analysis.
4. **The preview** says which paper it shows and has a tab for each set.
5. **Back** from New quiz, Edit quiz or the answer key asks "Leave without saving?" when something is not saved.

## 2. A quiz with no answer key

Why: the owner found that a quiz with no key could be scanned, with nothing said about the key.

1. The foot of the quiz page has only the Answer key button until every set has a key. It opens the first set without one.
2. A class with no sheets says "No sheets yet. Set the answer key first." A tap asks: Set answer key, or Scan anyway.
3. Scanning anyway saves the sheets. Their scores show once the key is set.
4. Not changed: Scan in the bottom bar, and a class that already has sheets, which opens Results.

## 3. The score after each scan

Why: "20/20 read" looks like a score and is not one (owner). This replaces "never a score" in
[2026-11-06-scan-anywhere](2026-11-06-scan-anywhere-design.md).

1. The saved card shows this sheet's score, such as "17/20 score", also when another try is the one that counts.
2. "2 blank" shows under it. Only blanks that cost points count: not an ungraded question's, nor one everyone gets.
3. No score while something is left to check, or with no key. A quiz with no points still shows answers read.
4. A retake says "Saved as try 2", also on a sheet moved to another quiz or class.
5. Students nearby may see the score. The owner knows and chose this.

## 4. Quiz page

A long line of sections wraps instead of running past the edge, on narrow phones and with large text.

## Commits

- `e789fe8`, `81e6e26`: the form, the preview and Back.
- `e42e86a`: no answer key. `29f0add`, `147cef8`: the score.
- `6da1336`: the line of sections. `ab7092b`: fixes from the review.

Checked on 2026-12-22: app tests, engine tests, the frames of real paper, and an update from a 1.1.0 database. The owner's phone
test of the final build was still open.
