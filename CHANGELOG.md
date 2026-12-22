# Changelog

What changed in BubbleLibre, for the teachers who use it. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## Unreleased

## 1.2.1 - 2026-12-23

### Fixed

- On the answer key, the letters A to E are side by side again, and A to D too when your phone's text is larger.

## 1.2.0 - 2026-12-22

Update every phone you use. A backup made in 1.2.0 can't be restored in 1.1.0.

### Added

- Sets, for different test papers side by side: choose up to four on New quiz or Edit quiz. Each set prints its own sheet,
  "SET A" or "SET B", and has its own answer key. Scan them all mixed: the app knows the set, and students shade nothing extra.
- Results shows each sheet's set, and Item analysis looks at each set by itself. A set with no key yet has a red asterisk.
- A key sheet you can print: in Answer key, tap Scan key sheet, then Print key sheet. Shade the right answers and scan it.
  It needs no name or Student ID, and one is enough for all the classes.
- If you scan a key sheet among the students' sheets, the app says so and saves nothing. You can use it as the answer key.
- Print the item analysis: every question, how many got it right, and the wrong answer most chose.
- Going back from New quiz, Edit quiz or the answer key asks first when you have changes that are not saved.
- The preview says which paper the sheet is for, A4 or Letter, and has a tab for each set.
- Choose A4 or Letter on New quiz or Edit quiz. The next new quiz starts with the last paper you picked. Once a quiz is printed
  or scanned, its paper stays.

### Changed

- New quiz and Edit quiz are simpler: paper size, sets and sheets per page are together under Paper. Paper size in Settings is now
  for student summaries, printed answer keys and item analysis.
- A quiz with no answer key asks for the key first. You can still scan from a class's row; the scores show once the key is set.
- After each scan, the scanner shows the student's score instead of how many answers it read, and says how many are blank.
- Support BubbleLibre is easier to find: a heart at the top of Quizzes, and the first row of Settings.
- Item analysis is on Results, under the chart, and on the quiz's page. It has one name everywhere (it was Hard questions), and
  it lists every question, most missed first.

### Fixed

- On a small phone, or with large text, a quiz with several sections no longer runs past the edge of its page.

## 1.1.0 - 2026-12-17

### Added

- Select all that apply: turn it on for a section when you make a quiz, and students shade every right letter. Choose
  one of four ways to score it. How to score explains each one, with examples.
- Points for each question: set them for the whole quiz, for a section, or for one question on the answer key.
- More than one right answer: pick two or more letters on a choose-one question, and any of them is right. Tap a picked
  letter again to drop it.
- A question left with no answer gives everyone the point. Save key asks first.
- Changing the points or how a question scores re-scores the sheets you already scanned. There is nothing to print again.

### Changed

- New quiz takes fewer taps. Pick classes and add sections on one screen, and the rest starts as it was on your last
  quiz. Edit quiz works the same way.
- Import Excel opens your files at once. "What should the file look like?" has the guide and a blank template, and it
  opens by itself if a file can't be read.
- Scan and Results are one tap apart.
- Settings is shorter. How to use, Report a problem, What's new and the links are now in Help and about.
- Restore shows each backup's file name, when it was saved, and if it is on the phone or in the cloud.
- Tap the preview of a sheet to see it full screen and zoom in.
- Removing a section asks first.
- If you cancel the first print of a quiz, the app asks if any sheets printed. Answer No and you can still change the
  questions and layout.

## 1.0.0 - 2026-12-13

The first version that is not a test build.

### Added

- Scan a sheet or an answer key from a photo already on your phone: tap Photos beside the shutter.

### Changed

- Scanning feels like taking a photo: the guide corners turn green as the marks are found, the photo stays on screen
  with "Reading…" while it is read, and the saved sheet stays in view a moment before it goes to the list.
- The Support screen says to check that the receiver's name starts with Max and the bank is MariBank before you pay.
- The app no longer lists storage or network permissions it never used.

## 1.0.0-beta.5 - 2026-12-12

### Changed

- The Support screen covers most of the account name on the QR card, and says the official QR is never sent by
  chat.
- Settings and Restore show a phone or a cloud icon for each place, and icons for each saving status.
- The Quizzes title is no longer cut short in test builds.
- Save now says which folder was not found, so you know which one to pick again.

### Fixed

- Tapping Save twice in Type answers no longer opens two dialogs.

## 1.0.0-beta.4 - 2026-12-11

### Added

- After each update, the app shows once what is new in that version. Settings → About → What's new shows every
  version's changes again, without going online.

## 1.0.0-beta.3 - 2026-12-11

### Added

- Type the answers or the score for a student with no sheet (a lost paper, an oral or make-up quiz). It shows as
  Typed everywhere, with an optional reason, and a later scan asks which one to keep.

### Changed

- Saving to your folders runs by itself about a minute after a change, also right after the app is opened. Settings
  shows "Saving in about a minute…", "Saving…" or "Saved", and each folder's menu has Save now.
- Settings opens faster.

## 1.0.0-beta.2 - 2026-12-10

### Added

- A test build says Beta: on its home-screen icon and name, beside Quizzes, and in Settings.
- Save your data to a folder on this phone, in the cloud (such as a Google Drive folder), or both. Pick each folder
  once in Settings. The gradebook there is updated a few seconds after you scan or change something, and the backup
  soon after; the last 10 backups are kept. The gradebook is for reading and copying: if you edit it, your copy is
  kept under its own name, never overwritten. Open folder shows the folder, and Restore offers those backups first.

## 1.0.0-beta.1 - 2026-12-10

The first build for testers.

### Added

- Print 2 answer sheets per A4 page and cut them in half.
- Type it in now: you can set the answer key before you print, so the key is never lost on the way to the printer.
- Add on a quiz opens a short list of your classes to tick, with New class at the end.
- Settings has Help and support: Report a problem, Message the developer, and a Support BubbleLibre screen with the
  developer's QR code.
- Settings has an About section with How to use, About BubbleLibre, Privacy and Website. These open in your browser;
  the app itself still never goes online.
- Settings shows the app's real version number.

- The scanner takes the sheet by itself once it is flat and sharp, then waits for the next one.
- After each saved sheet, it flies into the count at the bottom, so you see it was taken.
- Choose how scanning tells you a sheet is saved: sound and vibration, sound only, vibration only, or silent. Saved,
  Check this and Moved each have their own sound.
- Each flagged question on a student's sheet shows a close-up of the marks, so you can fix it without the paper.
- Sheets with no student show the date and time they were scanned, newest first.

### Changed

- New quiz says less: shorter labels, the rare settings under More options, a More below cue when the form scrolls,
  and every problem in red with its reason, right where it is.
- Results rows are numbered like the Students tab. A row opens that student's sheet for this quiz, and the sheet has
  a Summary button.
- The scanner guide is bigger and has the shape of the quiz's sheet.
- Students and Results share one All, To check and Missing control. Sort from the column header by last name, first
  name, ID or score.
- Passed is green, Below is red, Missed is orange and Excused is blue, on every screen. A student with no sheet shows
  Not scanned until the quiz is Done, then Missed.
- Scan asks for the class in a short list: the class you scanned last comes first, and classes with no students last.
- The flash is always off: its glare on pencil hid marks. Scan in a lit room.
- The scan words are shorter: "Point at the sheet", "Show all 4 corners", "Saved. Swap in the next sheet".
- The shutter sits in the middle; the flag and number beside it show how many sheets to check.
- The bottom bar is smaller and shows which tab is open.
- The printed sheet no longer says what to write with.
- Class lists sort Grade 7 before Grade 10.
- Shiny or light marks read better, and a mark the app is unsure of is flagged instead of guessed.
