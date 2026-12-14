# Quick New quiz, and a progress bar

Owner-approved approach A (2026-12-15). Ships as a `-beta` after Step 2.

## Why

The owner finds making a quiz hard: "madami kasing kailangan pipindotin". Even a plain quiz asks for five or six
choices: questions, choices, pass mark, class, and how the key goes in. Then come three folded boxes, Classes, Answer
key and More options, and two end buttons, Save draft and Next: answer key or Create and print. The owner wants it
simple and modern, with no step-by-step wizard. They also want a modern progress bar wherever the app is working.

## Goals

1. **A plain quiz in two or three taps:** type the name, check the summary line, tap Create quiz.
2. **Four things on the form:**
   - the name;
   - Questions (20, 50, 100, Custom);
   - Choices (T/F, A–C, A–D, A–E);
   - one **summary card**: class(es) · Pass N% · Answer key: <method>, with **Change ›**.
3. **The summary remembers the last quiz made:**
   - class(es), pass mark, key method;
   - ID digits, sheets per page, points each.

   Paper is not remembered here: it stays the Settings pref.

   A new quiz starts from those values. The first quiz ever starts from today's defaults: 70%, Type it in, the class
   the form was opened from, if any.
4. **Change ›** opens one sheet holding everything else:
   - classes;
   - pass mark;
   - answer key method (Type it in now, Scan a key sheet, Set it later);
   - date;
   - Student ID digits;
   - sheets per page;
   - points each;
   - instructions;
   - Mix question types.

   It shows the same fields and rules as today's boxes, moved, not rewritten. Done closes it, and the summary line
   updates.
5. **One primary button: "Create quiz".**
   - Type it in: the quiz is made and the answer key opens (today's Next: answer key path, then Save and print).
   - Scan or Later: the quiz is made and the print dialog opens (today's Create and print). A cancelled print keeps
     the quiz unprinted, as today.
   - The button is always enabled. Tapping it with a problem (no name, an ID that doesn't fit, a count that doesn't
     fit) shows the existing problem lines and opens Change › when the problem is inside it.
   - While working it shows a small spinner and ignores further taps.
6. **A progress bar for work in progress:** a thin animated bar under the top of the screen.
   - It shows only after 300 ms, so quick work never flashes.
   - It is indeterminate unless the work knows its size (making N sheets of a PDF, importing N students), then it
     fills.
   - **Every wait in the app** (owner, 2026-12-15):
     - Create quiz and Save changes;
     - printing sheets, the answer key and report cards;
     - importing and saving a class list;
     - saving a backup and the Excel gradebook;
     - restoring a backup;
     - reading a photo picked from the gallery.

     It is one shared widget.
   - The screen reader hears "Working" or the label.
7. **Edit quiz uses the same layout.** Its summary comes from the quiz itself, not the last quiz. Its existing
   rules stay: re-score, copy, locked fields.

## Non-goals

- Simplifying the other screens (Quizzes, quiz page, Classes, Scan, Results, Settings). That is the next project, a
  review with the ui-ux-pro-max skill showing "now vs simpler" first. The progress bar is app-wide now.
- A step-by-step wizard (owner: "ayoko ng step by step").
- Changing what a quiz is, how sheets print or how keys work.

## Anti-goals

- Hiding a setting so well that a wrong class or pass mark goes unnoticed: the summary line always names the class(es)
  and pass mark.
- A remembered value that is no longer valid, such as a deleted class or a per-page that no longer fits. It is
  dropped quietly back to the default, never used.
- Losing "make it now, print later": Create quiz with Set it later plus a cancelled print still keeps the quiz.

## Decided

- **Save draft goes.** The owner agreed: one button. An unprinted quiz is already a draft.
- **Pass mark moves into Change ›.** It is rarely changed and always shown on the summary line.
- **Remembered values are stored as prefs,** set when a quiz is created, not while typing. They are per phone, and
  backups carry them only if prefs are already backed up; the builder checks this.

## Decided by Claude after the builder check (owner may change)

- **Opened from a class (B) when the last quiz was for class A:** B replaces A. Opening from a class says which class
  is meant, and the summary line names it.
- **Paper stays the Settings pref.** It is not a remembered per-quiz value, so Settings keeps control and a Letter
  duplicate never flips it.
- **The sheet preview stays on the main form,** under the summary card. It costs no taps and is the only visual check
  of what prints.
- **The summary card replaces the footer summary line** ("20 questions · class · 1 per A4 page"), so the same facts
  are not shown twice.
- **Edit quiz:**
  - the main form holds the name, Questions, Choices (or the Edit sections row for a mixed quiz), the summary card,
    the "N sheets already scanned" note and the preview;
  - the card's key part reads "Answer key: N of M set" with Edit key;
  - Change › holds the same fields as on New quiz, plus "If a student retakes, which score counts?";
  - Delete this quiz stays at the bottom of the main form;
  - Edit keeps two buttons, Cancel and Save changes, because an edit is saved on purpose.
- **A mixed-type quiz** (duplicate, retake or Edit) shows the Edit sections row where Questions and Choices are.
- **Printing** gets the indeterminate bar, because a sheet PDF has nothing to count.

## Left to the builder

- **Copy of the summary when classes are many:** "3 classes".
- **Copy when none is picked:** "No class yet", with the existing note.
- **How the sheet scrolls and its title:** "Quiz settings".
- **Where the bar sits:** in `FormPage`/`TitledPage` or as an overlay.
- **Timing:** 300 ms delay, ~1.2 s indeterminate cycle, reduced motion respected.
- Keep `retake` and `duplicate` (New quiz from an existing quiz) working: their values come from that quiz, not the
  last quiz.

## Testing

- **A plain quiz:** name, Create quiz; the answer key opens; the remembered values apply next time.
- **Change ›:** each moved field still saves; the summary line updates.
- **A deleted remembered class** falls back cleanly.
- **Progress bar:**
  - not shown under 300 ms;
  - shown while a slow fake create or print runs;
  - determinate when a count is given;
  - semantics.
- **Goldens:** New quiz (light and dark, large text), the Change sheet, Edit quiz, the bar.
- Existing New and Edit quiz tests are updated for the moved fields.

## Approaches considered

- **A (chosen):** remember the last choices and show them as one summary line. Fewest taps, with the settings still
  in view.
- **B:** a "same as last quiz" button. Fast, but the settings are hidden, so a wrong class is easy to miss.
- **C:** tidy today's form. Cleaner, but the same number of taps, so it does not fix the problem.
