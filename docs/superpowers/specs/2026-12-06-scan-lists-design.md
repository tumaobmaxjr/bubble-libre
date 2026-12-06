# Scan and lists: design

The owner's feedback on 2026-12-06, translated, in four items:

1. "Why does the camera's capture button feel useless?"
2. "There should be an animation when a sheet is saved: take only the important part of the image, like what you
   save, with an effect that it was saved."
3. "When I create a class it's in alphabetical order. There should be sorting, ascending or descending, by date
   created or modified, but by default the newest or recently changed first." The owner said yes to Classes and to
   the Quizzes list.
4. "There should be a remove button when a sheet is opened, so I don't have to go through Choose student."

The hard rule: 0 silent errors. The owner wants things simple.

Boards, in `2026-12-06-scan-lists/`, each with a dark twin (`…Dark.dc.html`), before and after:

| Board | Size | Shows |
|---|---|---|
| `ScanShutter` | 390 × 3790 | Today; auto-capture working; stuck in dim light; after the tap |
| `SavedAnimation` | 390 × 6780 | Today; 5 frames of the motion; reduced motion; a problem card |
| `ListOrder` | 390 × 3520 | Classes before and after (Date, Name A to Z); Home as before (as built, see below) |
| `RemoveSheet` | 390 × 3830 | Today; the button; the confirm (one try, more tries); after |

The camera is drawn in camera colours, so it is the same in both themes, as in `ScanGuide` and `CameraDenied`.

## 1. What happens today (evidence)

### 1.1 The shutter

- **Auto-capture is always on.** There is no setting to turn it off. `ScanScreen._open()` starts `autoScan()`
  (`app/lib/engine/capture.dart`) on every camera it opens. The loop waits for `CaptureGate.feed()` to fire.
- **When auto fires** (`app/lib/engine/phone/capture_gate.dart`): all four corner squares are found, in 3 frames in a
  row (`steadyFrames`, one frame per 500 ms, so about 1.5 s), and each frame is sharp (`minSharpness` 150, the
  variance of the Laplacian). The squares must not move more than 1.5% of the frame between frames.
- **The shutter** is the 84 dp white circle in the bar (`CameraPane`, tooltip "Scan sheet"). A tap calls
  `ScanScreen._shutter()`, which calls `takeNow()`:
  - It takes a full photo **now**. It skips every gate check: squares, steadiness and sharpness.
  - It disarms the gate for this sheet (`reset(armed: false)`), so auto does not take the same sheet again.
  - If the engine refuses the photo, `rearm()` makes the retake automatic.
  - It is disabled while a photo is read or a card waits (drawn `white54`), and while the camera is off (`white38`).
- **So the shutter rarely matters.** With a clear sheet, auto takes the photo before a thumb reaches the button.
  Nothing on the screen says when the button would help.
- **There is one case where it matters: dim light.** Preview frames are noisier than a full photo, so `sharpness`
  stays under 150. Then `_feed()` sets `hint = 'Hold still'` on every frame, **for as long as the teacher waits**.
  "Hold still" is not the problem: the teacher is holding still. The way out (the shutter or the torch) is never
  named. This is a quiet dead end.
- **Hiding the shutter "while auto is on"** would mean hiding it forever, because auto has no off switch. Then the
  dim-light case has no way out at all.

### 1.2 Saving a sheet

- A read sheet goes to `ScanFlow.handle()` (`app/lib/screens/scan_flow.dart`). It is saved by `AppDb.addSheet` with
  `photo: o.photoWebp` and `nameCrop: o.nameCropPng`.
- **`photoWebp` is already "only the important part".** It is the sheet as the engine straightened it: cropped to the
  sheet, gray, WebP, long edge 1200 px (`ScanOutcome.photoWebp`, `phone_engine.dart:96`). The camera's original
  photo is never kept. The name crop is a strip of that same sheet.
- A clean sheet gives a `Saved` card (`scan_cards.dart`), which goes after 1.5 s, and `ScanSignal.saved` (a
  vibration and sound, by the feedback setting). The counter in the top row ("Grade 8 Rizal · 12 / 20", or "3 sheets
  saved so far" from Home) reloads through `Live`. **Nothing moves.** The number changes in place, where the eye is
  not looking.
- Scanning does not wait for a card that does not `wait`. `autoScan`'s `busy()` is
  `_busy || _flow.waiting || not the current route`. A `Saved` card does not wait.

### 1.3 Classes and Home order

- **Classes** (`class_lists_screen.dart`) lists `db.allClassLists()`, which is `ORDER BY name` (`db.dart:550`). A new
  class lands wherever its name falls, not at the top.
- **Home** (`quizzes_screen.dart`, title "Quizzes") has the "Scanning" card (`inProgress`, one quiz), then
  **Coming up** (no sheet yet, soonest quiz date first) and **Marked** (has a sheet, newest quiz date first). Undated
  quizzes are last in both (`homeSections`, `quiz_data.dart:377`). A quiz made today for next month lands at the
  bottom of Coming up.
- **The schema has no "changed" time** (`db.dart`, `schemaVersion` 8):
  - `class_lists` has `id` (autoincrement, so it is the order they were made), `name` and `color`. It has no date at
    all.
  - `quizzes` has `created_at`, `printed_at` and `quiz_date`. Ids are random, so made-order is `created_at`
    (`compareMade`).
  - `students` has `added_at`, `removed_at`, `left_at` and `back_at`. `sheets` has `created_at`.
- **The Students tab already has the approved pattern:** `SortHeading` (`widgets/student_filter.dart`). It shows an
  arrow on every sortable heading, faint up-down unless sorted. A tap sorts, and a 2nd tap reverses. It is at least
  48 × 48, with TalkBack labels like "Student, sorted A to Z".

### 1.4 Removing a sheet

- **Today the only Remove is on the check screen** (`check_screen.dart:361`), under the "Choose student" list of an
  unmatched sheet. It confirms with "Remove this sheet?" / "Its answers and photo are deleted. Scan it again to bring
  it back." / Cancel · Remove, then calls `db.deleteSheet`. The photo goes by `ON DELETE CASCADE` on `sheet_photos`.
- **A matched sheet cannot be removed at all.** Its screen (`student_sheet_screen.dart`) has no Remove. Only an
  unmatched sheet's "Choose student" leads to one.
- **A failed delete is silent there.** `_remove` awaits `deleteSheet` with no `try`. An error leaves the dialog
  closed and the sheet still there, with no message. The new button must not copy that.

## 2. Decisions

### 2.1 The shutter: keep it, and say when to use it

- **The shutter stays,** where it is and as it looks. It is the way out when auto won't fire. It is never hidden.
- **The gate notices when it is stuck.** When the gate is armed and says "Hold still" for 10 frames in a row (5 s),
  the hint becomes `CaptureGate.stuck` (copy in §3). "Hold still" means that all four squares are found but the frame
  is blurry or moving.
  - It stays until the gate fires, the sheet leaves, or the shutter is used.
  - Any other hint ("Show all four corner squares", "Cut the sheet in half first") resets the count. A shutter photo
    would be refused there anyway, because the engine needs the squares too.
  - The count is in frames, in `CaptureGate`, so it is pure, and the existing gate tests can drive it.
- **The stuck pill points at the shutter.** It is the dark hint pill with a down arrow glyph (`BoardIcons.arrowDown`),
  like "Got it" has its lift glyph. It is read out (`liveRegion`), as "Ready for the next sheet" is.
- **The shutter's label is "Take the photo now"**, for the tooltip and TalkBack, instead of "Scan sheet". It says
  what it does. While the camera is off, TalkBack reads "Take the photo now, disabled".
- **The key camera gets the same hint for free.** It uses the same `CameraPane` and gate.
- **Rejected options:**
  - Hiding the shutter while auto is on. Auto is never off.
  - A hint on a timer with no reason. The gate already knows why it is not firing, so the hint fires only when the
    shutter can help.

### 2.2 The saved animation

- **What plays:** the straightened sheet (`photoWebp`, the image the app keeps) with a check mark. It flies from
  where the sheet was into the counter's number. The counter's number gives one small bump.
- **When:** only for a `Saved` card, the clean case where the counter counts the sheet. In the any-quiz scanner it
  lands on "N sheets saved so far".
  - It does **not** play for `CheckQuestion`, `NoStudentId`, `UnknownId`, `AlreadyScanned`, `WhichClass`,
    `MovedQuiz`, `MovedClass`, `SavedNoKey`, `CutFirst`, `CantRead`, `Trouble` or the key camera. Those cards are the
    message, and nothing flies over them.
  - If the card changes to anything else mid-flight, the flight is removed at once. A new `Saved` restarts it with
    the new sheet.
- **The motion, 650 ms in all, from the moment the `Saved` card shows** (the vibration fires at 0 ms, as today):

  | ms | What is on screen |
  |---|---|
  | 0–120 | The sheet image fades in over the guide, at the guide's size, with a white 2 dp edge and radius 8. A 48 dp ink disc with a paper check pops in at its centre (scale 0.6 to 1, `easeOutBack`). |
  | 120–270 | It holds. |
  | 270–570 | It shrinks and flies to the counter's "12 / 20" (`easeInCubic`). It ends 28 dp tall, at 60% opacity. |
  | 570–650 | It fades out on the number. The number bumps (scale 1 to 1.15 to 1). The bar has already moved, through `Live`. |

- **It never slows scanning.**
  - It is an `IgnorePointer` and `ExcludeSemantics` layer in the pane's stack, above the guide and below the top
    row and the card.
  - It adds nothing to `busy()`, so the next sheet is read during it.
  - The image decodes at `cacheWidth: 360`.
  - The `Saved` card stays the live region. TalkBack reads it, not the motion.
- **Reduced motion** (`MediaQuery.disableAnimationsOf`): no image and no flight. A 22 dp check disc shows inside the
  counter pill, before "12 / 20", for 1.5 s (the `Saved` card's own time), then goes.
- **No photo** (null bytes, or a decode error through `errorBuilder`): only the check disc flies. It is decoration,
  so a missing image is not an error. The `Saved` card and the vibration still say "saved".

### 2.3 Classes and Home order

- **One new column on each:** `class_lists.changed_at` and `quizzes.changed_at`, both nullable `DateTime`. This is
  schema version 9.
- **What counts as a change:**
  - **For a class:** its own edits (name, colour), and any student added, edited, removed, put back, left or back.
    That is any insert or update on `students` with that `class_list_id`. Scanning a quiz does **not** change the
    class, because the class's list is the same.
  - **For a quiz:** its own edits (name, sheet layout, key, date, pass mark, retake rule, printed), its classes
    (`quiz_classes` added or removed), and its sheets: any sheet saved, fixed, matched, moved in or out, or removed.
    A quiz being scanned today is the quiz the teacher is working on.
- **SQLite triggers keep it, not the Dart write methods.** There are about 20 write methods (`addSheet`,
  `setResolved`, `setKey`, `addStudents`, `removeStudent`, …), and the list grows. A trigger can't be forgotten by
  the next new method, and that is 0 silent errors for the order. Each trigger sets `changed_at` to
  `CAST(strftime('%s','now') AS INTEGER)`, drift's own `DateTime` storage (unix seconds):
  - on `class_lists`: AFTER INSERT, and AFTER UPDATE when `changed_at` itself did not change (SQLite's
    `recursive_triggers` is off, so it can't loop either);
  - on `students`: AFTER INSERT or UPDATE, for `NEW.class_list_id` (and `OLD.class_list_id` when a student moves);
  - on `quizzes`: AFTER INSERT, and AFTER UPDATE when `changed_at` did not change;
  - on `sheets`: AFTER INSERT, UPDATE or DELETE, for the quiz of `NEW`/`OLD` (both when a sheet moves quiz);
  - on `quiz_classes`: AFTER INSERT or DELETE, for its quiz.
- **The migration (`from < 9`), inside the existing transaction:**
  - Add both columns.
  - Make the triggers. The same SQL goes in a new `onCreate` (`m.createAll()`, then the triggers), so new installs
    get them too.
  - Backfill quizzes: `changed_at` = the latest of `created_at` and its sheets' `created_at`, by an aggregate `MAX`
    over a `UNION ALL`, which skips NULLs.
  - Backfill classes: the latest `added_at`, `removed_at`, `left_at` or `back_at` of their students. A class with none
    stays NULL.
- **The sort key for "Changed":** `changed_at`, then made-order (class `id`; quiz `compareMade`). NULL counts as
  oldest. Old classes with no date then keep their made-order among themselves, newest made first, under every class
  changed since the update.
- **Backups:**
  - `VACUUM INTO` copies the triggers and the column.
  - Restoring a v8 backup runs the same `onUpgrade`, so it gets the column, the backfill and the triggers.
  - `backupContents` gains `if (version >= 9) SELECT changed_at FROM backup.quizzes` and `FROM backup.class_lists`.
  - A v9 backup on an older app is refused, as any newer backup is today (`version > schemaVersion`).
  - The workbook part of the backup (`backup_xlsx.dart`) does not show it.
- **The control: a sort strip,** the `SortHeading` pattern for a list without columns. It is one row, 48 high, above
  the list: the word "Sort" in muted 12, then the headings.
  - **Classes:** `Changed` and `Name`.
  - **Home:** `Changed`, `Name` and `Date`.
  - The sorted heading is ink, w800, with its up or down arrow. The others are muted, with the faint up-down arrow.
    A tap sorts by that heading, and a 2nd tap reverses.
  - **Changed** sorts newest first on its first tap (arrow down). **Name** sorts A to Z (arrow up), by `foldName`,
    so "Ángel" sorts with A. **Date** sorts soonest first (arrow up), with undated quizzes last both ways.
  - **The default is Changed, newest first,** on every launch. The order is kept while the screen lives, as the
    Students tab keeps its own. It is not saved.
- **Home keeps its sections.**
  - The Scanning card stays on top, as today: it is one quiz, picked by the latest scan.
  - Coming up and Marked keep their split. The chosen order applies **inside** each section, so a quiz made today is
    first in Coming up.
  - Date's two directions are the same in both sections.
  - Search filters, and the order still holds.
- **Classes:** the strip sits under Search and Import Excel, and above "Swipe left to edit". With no class there is
  no strip, and with a search that matches nothing the strip stays.
- **TalkBack:**
  - `SortKind` gains `changed` ("newest first" / "oldest first") and `date` ("soonest first" / "latest first").
  - Labels read "Changed, sorted newest first" and "Name, A to Z".
  - Hints read "sort oldest first", and for an unsorted heading "sort newest first".
  - The strip is a `Semantics(container: true, label: 'Sort')` group.

### 2.4 Remove on an opened sheet

- **A "Remove this sheet" text button** (trash glyph, red, `minimumSize` 48) at the end of the sheet screen's
  scrolled page, under the answers. It is below everything, as a destructive action, and in the same words as the
  check screen's.
  - It shows for **every** sheet: matched or not, with a key or not, a try or a retake-quiz sheet.
  - It is not in the bottom bar, which stays "Save and re-score" only.
- **The confirm is the existing one,** with one sentence more when the student has other tries:
  - The dialog has "Remove this sheet?", the body, and Cancel and Remove. Remove is a red `FilledButton`.
  - "Other tries" means the student's sheets on this quiz and on its retake quizzes, `sheetsOfStudent`, without
    this one.
- **What happens to tries:**
  - Tries are numbered by time (`inTryOrder`). Removing try 2 of 3 makes the old try 3 "try 2".
  - The try that counts is worked out again under the quiz's rule (`countedTry`, highest or latest).
  - With no try left, the student shows as Not scanned, or Missed once the quiz is Done, as if the sheet was never
    scanned.
  - Removing the original-quiz sheet of a student who has a retake-quiz sheet leaves the retake. It now counts alone.
  - Nothing else is deleted: the student, the quiz and the retake quiz stay.
- **Never silent:**
  - Remove deletes in one `deleteSheet` call (the photo goes by cascade), shows "Sheet removed." on the root
    messenger, and pops the screen with `true`. So the snackbar shows on the screen below.
  - If the delete throws, the screen stays and shows "Couldn't remove the sheet. Try again."
  - Cancel, or a tap outside the dialog, changes nothing.
  - The check screen's own `_remove` gets the same `try` and snackbar, so the two Removes behave the same.
- **From the scanner:** a `CheckQuestion` card's "Tap to fix now" opens this screen. When it returns `true`,
  `ScanFlow.forget(sheetId)` drops the sheet from `savedIds` and `movedThisVisit`. Then "3 sheets saved so far",
  "1 moved" and the to-check pill never count a sheet that is gone.

## 3. Copy

| Where | Text |
|---|---|
| Stuck hint (`CaptureGate.stuck`) | Too dark or blurry. Tap the button to take it.(owner, 2026-12-06) |
| Shutter tooltip and TalkBack | Take the photo now |
| Sort strip label | Sort |
| Sort headings | Changed · Name · Date (Date on Home only) |
| TalkBack, sorted | Changed, sorted newest first / oldest first · Name, sorted A to Z / Z to A · Date, sorted soonest first / latest first |
| Sheet screen button | Remove this sheet |
| Confirm title | Remove this sheet? |
| Confirm body | Its answers and photo are deleted. Scan it again to bring it back. |
| …when other tries exist | Its answers and photo are deleted. Scan it again to bring it back. The other try stays. / The other 2 tries stay. |
| Confirm buttons | Cancel · Remove |
| After removing | Sheet removed. |
| Remove failed | Couldn't remove the sheet. Try again. |

The saved animation has no words. The `Saved` card keeps its copy.

## 4. Edge cases

- **Stuck hint, then the sheet leaves:** after 5 frames with no square (`leftFrames`), the gate re-arms and the hint
  goes back to "Show all four corner squares". The count starts again.
- **Stuck hint, then the light improves:** the gate fires as usual. The hint becomes "Got it…".
- **Stuck hint and Cut first:** cut first wins. The count only runs on "Hold still".
- **Shutter tap while stuck:** `takeNow()` already resets the gate (`hint = taken`), so the stuck pill goes.
- **Big text (2.0):** the stuck pill is up to 3 lines. It joins the pane's `IndexedStack` of hint sizes, so the guide
  is laid out above the tallest hint and no pill covers it.
  The stuck copy is no longer than "Got it…", so the room and the guide keep today's size at 1x. The stuck pill alone
  caps its text scale at 1.5 (`withClampedTextScaling`): at 2.0 it would be taller than the camera.
- **Two sheets saved within 650 ms:** the second restarts the flight. Only one flight is ever on screen.
- **Saved, then a problem card mid-flight:** the flight is removed at once, and the card is never covered.
- **Leaving the scanner mid-flight:** the controller is disposed with the screen.
- **The camera turns off mid-flight:** the camera-off state replaces the stack, flight included.
- **Classes with equal `changed_at`** (unix seconds, so the same second): made-order decides, newest made first. The
  list never reshuffles between loads.
- **A class whose student is moved to another class:** both classes change, because the trigger runs on `OLD` and
  `NEW`.
- **Deleting a quiz or a class:** the triggers touch a row that is being deleted. That is harmless, and the row is
  gone.
- **Restore while a sort is chosen:** the restore rebuilds every screen (`main.dart`), so the order goes back to
  Changed, newest first.
- **Remove on a sheet already gone** (removed on another screen, or replaced by a rescan): the screen already shows
  "This sheet is gone." with no button, as today.
- **Remove while the scanner is open underneath:** the scanner's counter reloads through `Live`, and `forget` keeps
  its visit counts true.
- **The sheet screen opened from Moved sheets:** the moved list reloads from the database, so the removed sheet drops
  out.

## 5. Tests (TDD: the builders write them first)

- **Gate:** 10 frames of four sharp squares that move, or of low sharpness, give `CaptureGate.stuck`. 9 do not.
  - A frame missing a square resets the count.
  - A fire, a re-arm and a `reset(armed: false)` each clear it.
- **Pane:** a source whose hints stream says `stuck` shows the pill with the arrow, and it is a live region. The
  shutter's semantics label is "Take the photo now".
- **Saved animation:**
  - A `Saved` card starts a flight. `CheckQuestion` and `NoStudentId` do not.
  - A problem card mid-flight removes it.
  - With `disableAnimations` the check shows in the counter and no image is drawn.
  - The fake's next auto photo is read during the flight: its `capture` call count goes up before 650 ms.
- **Order (data):**
  - A v8 database migrates to v9 with the backfill and the triggers.
  - `addStudent` on class A makes A newest. `addSheet`, `setResolved` and `deleteSheet` each make their quiz newest.
  - `updateQuiz` does not loop.
  - A v8 backup restores and gets the triggers. `backupContents` reads a v9 backup.
- **Order (screens):**
  - Classes and Home open sorted Changed, newest first.
  - A tap on Name gives A to Z, and a 2nd tap gives Z to A.
  - Home's sections keep their split, and Date sorts soonest first.
  - The TalkBack labels read as in §3.
- **Remove:**
  - Matched and unmatched sheets both show the button.
  - Confirm removes the sheet and its photo, pops, and shows "Sheet removed."
  - Cancel keeps it.
  - A delete that throws shows "Couldn't remove the sheet. Try again." and stays.
  - The other-tries sentence shows for 1 and for 2 other tries.
  - Removing try 2 of 3 renumbers the old try 3 to try 2 on the student's report.
- **Goldens (light and dark where the screen has a theme):**
  - `scan_stuck` and `scan_stuck_big_text`;
  - `saved_flight_0`, `saved_flight_200`, `saved_flight_450` and `saved_static`;
  - `classes_sorted_date` and `classes_sorted_name`, each with its `_dark` twin (as built; Home has none);
  - `sheet_remove_button` and `sheet_remove_confirm_tries`.

## 6. Questions for the owner

1. **A class's "changed":** should scanning a quiz for a class also move the class up? The default is no. Only the
   class's own edits and its students count.
2. **Home's Date order:** keep "Date" as a 3rd heading, which gives today's agenda order (soonest first)? The default
   is yes. Without it, the date is still shown on each row, but the agenda order is gone.
3. **Remembering the order:** should the chosen order be kept after the app is closed? The default is no: it opens
   on Changed, newest first, every time, as asked.
4. **The stuck hint's delay:** is 5 s right, or sooner?
5. **Found while reading, outside this batch:** on a phone with no flash, a tap on the torch does nothing.
   `_toggleTorch` drops `false` without a word. Now that the stuck hint says "Turn on the light", should that tap
   say "This phone has no light"? It would be one line.

## Owner's answers, 2026-12-06
1. **Scanning counts as a change.** A scan for a class moves it to the top of "Changed, newest first".
2. **The order is not remembered.** Classes and Home always open sorted Changed, newest first; a chosen order lasts only while the screen is open.
3. **5 s is right** for the "Can't get a sharp photo" hint.
4. **A torch tap on a phone with no flash says so:** a snack bar "This phone has no flashlight." Never silent.
5. **Date on Home** stays, as designed (not asked otherwise).

## Owner, 2026-12-06 (as built)
The owner looked at the built list order and asked for three changes. They replace §2.3 where they differ.
1. **No "Sort" label.** The strip is only its headings and arrows, on every screen. It is no longer a `Semantics`
   group labelled "Sort".
2. **Classes: "Changed" is now "Date".**
   - Two headings: **Date** and **Name**. Date is still the default, newest first, with the same `changed_at` meaning
     (edits, student changes and scans). Its first tap is newest first (arrow down); a 2nd tap gives oldest first.
   - TalkBack: "Date, sorted newest first" / "Date, sorted oldest first"; Name is unchanged ("Name, sorted A to Z").
   - `ListOrder` is `date` and `name`. `SortKind.changed` is gone, and `SortKind.date` now says newest / oldest first.
3. **Quizzes (Home) goes back to the previous design.** No sort strip and no order: Scanning, Coming up (soonest first)
   and Marked (newest first), undated last, as before. `homeSections` is as it was, and the Home goldens and
   `home_test` are restored. Schema 9 and `changed_at` stay, because Classes uses them.
