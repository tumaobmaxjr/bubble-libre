# Fewer taps in Scan, Results and Settings

Approved by the owner on 2026-12-17, from a side-by-side of now and simpler. Small change: this is the spec and the plan.

1. **Scan to Results, 1 tap (was 2 or more).** Once a sheet is saved, a round **Results** button sits right of the shutter,
   as Photos does on the left. With a sheet to check, the yellow flag pill keeps that place; it opens Results already.
   The any-quiz scanner opens the quiz and class of the newest sheet saved this visit. Off while a card waits or a sheet
   is read, like Photos.
2. **Results to Scan, 1 tap (was 2).** A **Scan** button at the foot of Results opens the scanner for that quiz and class.
   The "Staff only" line moves to the end of the list. With a scanner open underneath, the button is not there (as
   Rescan): Back returns to it, and two never open the camera.
3. **Settings: 12 rows (was 18).** Report a problem, Message the developer, What's new, How to use, About, Privacy, Website
   and the version move to one page, **Help and about**. Support BubbleLibre stays on Settings (owner). Paper size is
   A4 | Letter on its own row: 1 tap, was 2.

**Cost, accepted by the owner:** the rows that moved take one more tap.

**Approaches set aside:** the flag pill opening Check directly (a teacher mid-stack could not get back to scanning as
easily); a collapsed "More" section in Settings (hides rows and still makes a long page).

## Tasks (test first)

1. `scan_screen.dart`, `camera_pane.dart`: `CameraButton`, shared by Photos and Results.
2. `results_screen.dart`: the footer.
3. `settings_screen.dart`, new `help_screen.dart`.
4. Goldens, CHANGELOG, canvas.
