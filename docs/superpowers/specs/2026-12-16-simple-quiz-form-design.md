# New quiz with everything in reach

Revises [2026-12-15-quick-new-quiz](2026-12-15-quick-new-quiz-design.md) after the owner tried it on the phone.
Status: approved by the owner (2026-12-16).

## Why

Adding a section takes 5 taps and a scroll (Change › → Mix question types → Add a section → Use these sections →
Done), and nothing on the form says a section can be added. Changing the class takes 3 taps. The sheet preview fills
the screen. The owner could not see the progress bar.

## Goals

1. **Sections on the form.** One card per section: type (T/F, A–C, A–D, A–E) and Questions (− number +, the number can
   be typed). **+ Add section** under the cards. With two or more, each card has a remove button. No Sections page.
2. **Class on the form.** A chip per class; tap to pick or drop; **+** adds a class. Many classes: the first few and the
   picked ones, then "All classes".
3. **One line for what rarely changes:** "Pass 70% · Key: type it in ›" opens Quiz settings: pass mark, answer key,
   date, ID digits, sheets per page, instructions. With one section,
   Points each is here too; with two or more, it is on each section's card.
4. **A small preview.** A thumbnail about 96 wide beside "Preview · tap to enlarge". A tap opens the page full screen
   with pinch to zoom, the same viewer as a scanned sheet's photo. The quiz page's preview does the same.
5. **Edit quiz** uses the same form. Its locks and "printing new sheets" notes stay.
6. **A progress bar that is seen:** shown at once, stays at least 500 ms, thicker, with its label in the middle of the
   screen. Also on creating a class and adding imported students.
7. **A cancelled print does not have to lock the quiz.** It is still locked before the print dialog (edc4e4d). When
   Android then says "cancelled" on a first print, ask once: "Did any sheets print?" **No** unlocks it, **Yes** keeps
   the lock. We ask because a job stopped halfway is also "cancelled", and changing the layout under printed sheets
   would mark them wrong. A print error or no answer keeps the lock.

## Non-goals

- "Select all that apply" as a section type to pick (the app can score it, but no screen makes one): the owner decides later.
- Class import in fewer taps: next, on its own. Then the review of Scan, Results and Settings.
- A step-by-step wizard.

## Approaches

- **Everything on the form (picked, owner 2026-12-16):** 1 tap to add a section, 1 to change the class; the form is a
  little longer, which the small preview pays for.
- **Keep the Sections page, with a clear button to it:** less work, still 3 taps.

## Rules kept

- The remembered defaults, the problems shown at their fields, and the kept old section types (shown, not changed).
- Tap targets of 48, large text, dark theme, reduced motion and screen-reader labels.

## Checks

- A test counts the taps: add a section = 1, change class = 1.
- The preview opens and closes; an unreadable one cannot be opened.
- First print cancelled + No: layout free. + Yes, a print error, or a quiz printed before: still locked.
- The enlarged page is sharp enough to read: it renders at a higher dpi than the thumbnail.
- Progress: visible on the first frame, at least 500 ms, gone after an error too.
- The owner's phone test before the merge into `dev`.

## Owner's changes after the phone test (2026-12-16)

- **Classes:** one field that opens a list that scrolls, not chips: a teacher may have many classes.
- **Preview:** big again, as before; a tap still opens it full screen.
- **Removing a section:** a red button and a warning first.
- **Add section:** filled in ink with a yellow +, as the canvas draws Scan, so it is seen.
- **Colours come from the canvas only** (ink, paper, yellow, red, the status and class colours). A blue, teal or violet
  accent was tried on 2026-12-16 and dropped: the owner wants the canvas's colour codes.
- **No progress bar** (owner, 2026-12-17: "no more progress bar"). Goal 6 is dropped. Backups, restore, the gradebook and an
  import of 100 or more students keep the small spinner they had in 1.0.0.
- **Paper size, sets and sheets per page** are together under Paper on the form since 2026-12-22, and Back asks before unsaved
  changes are lost: [2026-12-22](2026-12-22-quiz-form-and-scan-score-design.md).
