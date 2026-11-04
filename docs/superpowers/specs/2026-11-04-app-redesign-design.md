# BubbleLibre app redesign: design

**Status:** draft for the project owner · **Date:** 2026-11-04

Builds on `2026-11-03-bubblelibre-v1-app-design.md` (the v1 spec). Terms follow `GLOSSARY.md`.
Items marked **(my call)** were decided by the designer, not the project owner; the owner can
overturn them. Everything else was said or chosen by the owner in the brainstorm.

**Superseded look:** the app design v2 canvas (`2026-11-04-app-design-v2/`, one `.dc.html` per
screen) replaces this spec's look and wherever it says something different. This spec still holds
where the canvas is silent.

## Intent

The owner ran v1 on their phone and found it "too generic and ugly": it looks like a default
Flutter app. They want a redesign with very good UI/UX that is clearly not ZipGrade (the app
Philippine teachers already know), and a scanning flow that beats ZipGrade's rather than copying it.
They later added: "too boring, too simple and minimalist", so the result needs personality,
graphs, statistics, icons and quiz dates, not just a new coat of paint.

Inspiration the owner chose: **Halide** (the camera app). The viewfinder fills the screen, there is
little chrome, controls sit under the thumb, and it feels tactile.

## The real exam day

The owner's own setup: sitting at a table, phone in one hand, each sheet laid flat on the table,
the other hand swapping sheets. Other setups the design must still handle **(my guess, owner said
"idk")**: walking the room scanning sheets on students' desks, and grading at home on a lap in poor
light. So scanning needs no tap per sheet, a torch under the thumb, and any sheet rotation.

Problems the owner hit in v1's scan screen:
- They could not tell when a sheet was done: the status text at the top was easy to miss.
- The growing result list at the bottom covers the camera.

## Goals

1. Scanning a stack never stops: no tap per sheet, a clear signal per sheet, and doubtful sheets
   wait in a pile instead of interrupting.
2. The whole app has one distinctive look ("Instrument", below) in light and dark.
3. Teachers see how the class did: statistics and graphs per quiz and class.
4. Quizzes have a date (when the quiz is given) and show when they were made.
5. All v1 behaviour keeps working. **(my call)** Tests may change their expected on-screen wording
   and layout where the redesign changes it on purpose (for example "12 of 20 scanned" becoming the
   new counter); what each test checks about behaviour must still hold.

## Non-goals

- **Evidence photos** of each scanned sheet: filed as issue #5 for separate work. This redesign
  only leaves a slot for the photo on the student's sheet screen.
- Reminders or notifications for scheduled quizzes.
- Any change to the scanning engine (`app/lib/engine/`) or the auto-capture gate logic. Their UI
  changes; their behaviour does not.
- New languages (still English only).
- Sharing quizzes between phones, sync, accounts.

## Anti-goals

- Missing a scan result because it was not noticed (the v1 problem).
- Anything covering the sheet in the viewfinder for more than a moment.
- Interrupting the stack for a doubtful sheet (unless the teacher chooses to).
- A pretty but slower flow: more taps per sheet than v1.
- Any network access (ADR-0006), or any wrong score shown without a flag.

## Constraints

- Offline by construction: no `INTERNET` permission, fonts and icons bundled, nothing fetched.
- Keep passing: `cd app && flutter test`, `flutter test -d flutter-tester
  integration_test/flow_test.dart`, `flutter analyze`. Goldens may be regenerated where the look
  changes on purpose.
- Accessibility: WCAG AA contrast in both light and dark, touch targets of at least 48 dp, works
  with large system text, screen-reader labels (including a text summary for every chart).
- Budget Android phones: drawing must stay smooth over a live camera preview.

## Decided how

### Scan screen (option B from the brainstorm)

- The camera preview fills the screen. At the bottom, in thumb reach: **torch**, **shutter**,
  **Done**. Back is top-left. Auto-capture works as today.
- **Counter at the top**: "23 scanned", plus a yellow "2 to check" pill once there is something to
  check. Tapping the pill opens the check screen. This replaces v1's growing list and tally drawer.
- **One result card above the thumb** after each scan: the student's name and the score
  ("Juan Dela Cruz, 42/50, Saved"). Only the latest result shows; it fades after about a second
  **(my call: ~1.5 s)**. The camera is ready for the next sheet at once.
- **A sheet that needs a check** gets a yellow card that says what is wrong ("Check Q12" or
  "Student ID not on the list") and "tap to fix now". Tapping opens the check screen for that
  sheet; ignoring it leaves the sheet in the "to check" pile for the end. The card stays a little
  longer **(my call: ~3 s)**.
- **Unreadable photo** (blurry, a corner cut off, too dark): no sound, just the existing refusal
  message or gate hint in the same card position, and auto-capture retries. No new hints are added.
- The duplicate-student question ("Replace or keep the first?") stays as in v1, restyled.

### Sound and vibration

Owner: the teacher chooses beep, vibrate, or both. **(my call)** for the rest:
- **Saved:** one short high beep plus one short vibration.
- **Needs a check:** a different sound (two lower beeps) plus a double vibration.
- **Unreadable:** no sound and no vibration; the on-screen hint is enough.
- **No tick when the corners lock on.** In a quiet exam room four ticks per sheet across 40 sheets
  is noise. Lock-on feedback uses the gate's existing text hints ("Show all four corner squares",
  "Hold still"), restyled in the result-card spot. No corner outlines are drawn: that would mean
  passing marker positions out of the capture layer, which this redesign does not touch.
- Setting: Sound / Vibrate / Both, default Both, reachable from the scan screen and remembered.

### Look: "Instrument"

Chosen by the owner from three personalities (Bubbles, Instrument, Color folders). The app should
feel like a precise tool, like Halide:
- Big, bold, tabular numbers for scores and stats; tick-mark rulers and small charts.
- Black and white, with **yellow `#FFE14D` reserved for "needs you"** (to check, needs review).
  Wrong-answer and below-passing marks use a red that passes AA in both themes. **(my call)**
  Primary buttons are ink-black on light, near-white on dark (not yellow, so yellow keeps its one
  meaning).
- **Light and dark follow the phone's setting** (owner liked both). The camera screen is always
  dark.
- Font: keep the bundled Atkinson Hyperlegible Next **(my call: it is already bundled, made for
  legibility, and has tabular figures)**.
- **Icons on every action and status** (owner asked). **(my call)** Flutter's bundled Material
  icons (outlined style), so no new dependency and they work offline.
- Main action of each screen is a full-width pill button pinned at the bottom.
- Sentence case everywhere, no all-caps labels, no gradients, no decorative card grids.

### Home

- Title "Quizzes", class lists icon top-right, **New quiz** at the bottom.
- **Coming up:** quizzes dated today or later, soonest first. Each row: a date tile ("Mon 10",
  today highlighted), the name, and what is still to do with an icon ("Not printed yet",
  "Printed, key set", "38 of 40 scanned"), with a yellow count when something needs checking.
- **Done:** quizzes dated before today, newest first, each with a tiny score chart and the MPS.
- **(my call)** A quiz with no date is placed by its made date. A quiz with scans dated today
  stays in Coming up for that day.
- **(my call)** Quizzes are not linked to classes (as in v1). "38 of 40 scanned" refers to the
  class scanned most recently for that quiz; before any scan the row says what is left to do
  instead. The MPS and mini chart on a Done row pool all classes.
- **(my call)** "to check" counts work in the same way as v1 (each open flag and each unmatched
  sheet counts once).

### Quiz dates

- **New quiz** asks for the quiz date (date picker, default today, can be left as today).
- The made date is recorded automatically.
- The quiz date can be changed later, even on a printed (locked) quiz: it is not part of the sheet
  layout. **(my call)**
- Existing quizzes after the upgrade: quiz date and made date both unknown; they show without a
  date and sort last in Done. **(my call)** This needs a database schema version bump; issue #5
  also needs one, so whichever lands second takes the next number.

### One quiz

- Title, quiz date, made date (with a calendar icon).
- Status tiles with icons: **Print** (done or not), **Answer key** (set or not), **Check** (yellow,
  with the count, only when something needs checking). Tapping a tile opens that step. Edit /
  Edit a copy stays as an icon top-right.
- **Stats for one class** (the class picker shows when the quiz has more than one class):
  - **MPS** (mean percentage score) as a big number.
  - A **score chart**: how many students fall in each score band, with the 75% passing line.
  - **Passed / highest / lowest.**
  - **Item analysis** entry.
  - **Students** entry: opens the Results list for that class (one per class, as v1's results
    rows). **(my call)**
- **Scan** is the bottom button (disabled with a reason until the key is set, as in v1).

### Statistics definitions **(my call, from DepEd practice; owner agreed to MPS and item analysis)**

- Only sheets with a final score count (no open checks), as v1's average already does. The screen
  says how many are left out ("2 waiting for a check").
- **MPS** = mean of the students' percent scores.
- **Passing** = percent ≥ 75. Fixed for now.
- **Score chart:** 10 bands of 10 percentage points; bands below 75% drawn in red.
- **Item analysis** per scored question: the share of students who got it right (same exact-match
  rule as scoring, no partial credit), and the most
  picked wrong answer. Tabs: **Most missed** (lowest first), **All questions** (in order).
  **Save as CSV** writes one row per question: question, percent correct, most picked wrong answer
  and its count. This replaces the v1 non-goal "per-question analysis".

### Results and the student's sheet

- Results list (per quiz and class): name, ID, score, red when below 75%, yellow "needs review"
  when open checks remain. **Save as CSV** stays.
- **Tapping a student opens their sheet** **(my call: a new screen)**: score, the name crop, every
  question with their answer and right/wrong, open checks with "Fix", and a placeholder area where
  the evidence photo from issue #5 will appear.

### Other screens

Class lists, class list, sections editor, answer key and check screens keep their behaviour and
get the new look, icons and the bottom-pinned main button. The key and check screens' camera parts
use the same full-screen camera layout as the scan screen.

## Mockups

From the brainstorm, in `.superpowers/brainstorm/233582-1793733564/content/` (git-ignored, local
only): `scan-result.html` (option B chosen), `character.html` (Instrument chosen),
`stats-dates-icons.html` (home, quiz and item analysis; accepted). They are directions, not pixel
specs.

## Left to the builder

- How the beeps are produced (a small bundled sound file or the platform's tone generator), as
  long as nothing is fetched and no network SDK is added.
- Drawing charts directly (no chart library expected; they are simple bars).
- Animation details, exact spacing and type scale, within the look above.
- Where the sound setting is stored.
- Splitting the work into steps and the order of screens.
- Test approach for new screens, following the existing `test/screens/` harness; regenerating
  goldens that change on purpose.
