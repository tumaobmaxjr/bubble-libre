# UX batch: design

Source: Phase 2 of the roadmap (`~/.claude/plans/peaceful-popping-crab.md`), items 1 to 8, issues #14 and #15, and
the owner's notes of 2026-12-05. Boards: `2026-12-05-ux-batch/*.dc.html`. They use the tokens, type and components of
`2026-12-04-quick-wins/`. Each board has a dark twin, except `ScanGuide`, which shows only the camera, and the camera
looks the same in both themes. The `before_*.png` files there are today's goldens. The boards show them under "Before".

**What is new in the look.**
- Seven status colours in `theme.dart` (§6).
- `FormError` turns red.
- `FormPage` gets a scroll cue.
- The rest reuses the parts the app already has: the segmented track, `showPaperSheet`, `RuledRow`, `StatusPill`
  and `FormError`.
- Every tap target is 48 or more. Every status keeps its word or glyph.

## Boards

| Board | Shows |
|---|---|
| `NewQuiz` / `NewQuizDark` | Before. After: the shorter form, the scrollbar and the More below fade. More options open. Next tapped with two problems. A greyed choice explains itself, and the note counter goes red |
| `KeyBeforePrint` / `KeyBeforePrintDark` | #14: Next: answer key, then the key screen with Save and print. Back from the key without saving. Scan a key sheet: the camera card that says what to do |
| `ClassPicker` / `ClassPickerDark` | #15: before. A class row with no sheets opens Scan. The class sheet. Too-long IDs with sheets out. The raise note with no sheets out |
| `ResultsFocus` / `ResultsFocusDark` | Before. Numbered rows with status pills and scores. The sheet screen with the Summary button. The mark sheet with See summary |
| `ScanGuide` | Before. The A4 guide. The landscape half sheet. The neutral scan-anywhere guide |
| `SortFilter` / `SortFilterDark` | Before. The Students tab: the All · To check · Missing control, the sort in the header, the right-edge fade, status colours in the cells. A filter on. The sort sheet |
| `StatusColours` / `StatusColoursDark` | Every status token with its hex and contrast. The bar, the pills and a summary row in use |
| `SettingsAbout` / `SettingsAboutDark` | Before. Help and support (Support BubbleLibre, Report a problem, Message the developer), then About with the real version, How to use and the rows that open the browser. The two snack bars (§7 addendum) |
| `SupportScreen` / `SupportScreenDark` | The in-app Support screen: the MariBank QR Ph card on white, the official-QR line, where support goes, the Supporters block with Message the developer. How the QR stays scannable. The Messenger snack bar (§7 addendum, owner's final copy of 2026-12-06) |

## 1. New quiz is easier

(1a: fewer words, the scroll cue and the problem marks; 1b, below: #14.)

### Decisions

1. **Fewer words.** The labels become `Quiz name`, `Questions`, `Choices`, `Pass mark`, `Classes`, `Answer key` and
   `More options`.
   - The pass helper reads `14 of 20 to pass`.
   - The key method lines shrink (see Copy).
   - The footer names the class rather than a head count: `20 questions · Grade 8 Malunggay · 1 per A4 page`.
2. **The rare settings move under More options**, in this order:
   - Student ID digits;
   - Date;
   - Sheets per A4 page;
   - Instructions (was "Instructions for students");
   - Mix question types (was in the main list; it still opens the sections editor).

   The closed summary line names what is set: `Wed, Nov 11 · 6 ID digits · 1 per page`. When the quiz has mixed
   sections, the Questions and Choices controls are replaced, as today, by the sections summary row. That row stays in
   the main list, because it is no longer rare once used.
3. **The scroll cue, on every `FormPage`.** New quiz, Edit quiz and New class all get it.
   - A `Scrollbar` with `thumbVisibility: true` shows while the list is longer than its viewport. The thumb is 4 wide,
     `muted` at 70%.
   - A 64-high fade from transparent to `paper` lies over the bottom of the list, with a `More below` pill on it
     (`soft` fill, `outline` border, an arrow glyph, 13/700, 48 to tap).
   - Tapping the pill scrolls down 80% of the viewport in 300 ms. The fade and the pill hide once the list is within
     8 px of its end, and come back when it scrolls up.
   - The pill is excluded from semantics. Screen readers already announce the list as scrollable.
4. **Problems are marked in red, with the reason, where they are.** (Simplified on 2026-12-06: a red border and one
   reason, and the footer counts. See "Owner's phone test", C.)
   - `FormError` becomes red: its icon and its bold words use `palette.red`.
   - A field with a problem gets the theme's `errorBorder` (red). Its label turns red and gains the 16 px error glyph,
     so the colour is never the only sign.
   - The Classes box and the pass-mark chips row are marked the same way, through their label.
5. **The buttons stay on, and a tap shows every problem.** Today an empty name greys Create out and says nothing
   (`new_quiz_screen.dart:176`).
   - Now `Save draft` and the primary button are on whenever the form is not busy.
   - A tap while anything is wrong does not save. It marks every problem, scrolls the first one into view, focuses
     its field if it has one, and puts the list in the footer.
   - Until that first tap, an empty name is not red: a fresh form is never all red. A value the teacher typed that is
     wrong (a custom pass mark, a custom count, an over-long note) is red at once.
   - This replaces "Create and print off" in the quick-wins ID rule. The ID line and its `Use {N} digits` fix are
     unchanged.
6. **A greyed choice says why.** A preset count that does not fit (for example 100 with A to E) stays greyed, but it
   can be tapped. A tap selects nothing and shows a muted info line under the control, with the existing fit text.
   The line goes away on the next change.
7. **Edit quiz** shares `QuizForm` and `FormPage`, so it gets items 3 to 6 too. Its primary button stays `Save`.
   Its locked fields keep their lock text.

### Copy

| Where | String |
|---|---|
| Labels | `Quiz name` · `Questions` · `Choices` · `Pass mark` · `Classes` · `Answer key` · `More options` |
| Name placeholder | `For example, Math Quiz 4` |
| Pass helper | `{14} of {20} to pass` |
| Key method | `Type it in now` / `Tap each right answer` · `Scan a key sheet` / `Fill in one sheet, then scan it` · `Set it later` / `Add it before you scan` |
| More options rows | `Student ID digits` / `Columns on the sheet` · `Date` · `Sheets per A4 page` (Letter: `Sheets per Letter page`) · `Instructions` / `Prints on every sheet` · `Mix question types` / `Different choices in one quiz` |
| More options closed | `{Wed, Nov 11 \| No date} · {6} ID digits · {1} per page` |
| Footer summary | `{20} questions · {Grade 8 Malunggay \| 2 classes \| no class yet} · {1 per A4 page \| 2 per A4 page}` |
| Scroll pill | `More below` |
| Name empty | `Give the quiz a name.` |
| Pass mark not 1 to 100 | `Type a number from 1 to 100.` |
| Custom count | the existing `countError` text, unchanged |
| Note too long | `Shorten it to {60} characters to fit {2} per page.` (1 per page: `Shorten it to 160 characters.`) and the counter `{84} / {60}` in red |
| Greyed preset tapped (muted, info glyph) | `{100} won't fit: {A to E fits up to 88 on A4}. Pick fewer choices or a custom number.` |
| Footer, after a tap with problems | `Fix 1 thing above: {Quiz name}.` · `Fix {2} things above: {Quiz name}, {Pass mark}.` (field names in screen order: Quiz name, Questions, Pass mark, Classes, Instructions) |
| Screen reader, a field with a problem | `{label}, {reason}` |

### Edge cases

- **The keyboard is up.** The footer hides, as today. A tap on Done with problems still scrolls to the first one.
- **Large text.** The fade and the pill keep their place. The pill's words wrap at 2× and its height grows.
- **A short form that does not scroll** (Edit quiz with More options closed on a tall phone) shows no thumb, no fade
  and no pill.
- **A problem inside a closed More options** (an over-long note) opens More options when the tap reveals it.
- **Save draft with an empty name** is a problem too. Drafts need a name to be found again.
- **A retake quiz** keeps its prefilled name, so it never starts with a problem.

## 1b. The answer key before printing (#14)

### Decisions

1. **Type it in now.** The primary button reads `Next: answer key`.
   - It makes the quiz, as Create does today.
   - Then it replaces New quiz with the Quiz screen and pushes `KeyScreen(start: typeIn, thenPrint: true)`.
   - Nothing prints yet.
2. **The key screen, with `thenPrint`:**
   - It shows `Set the key, then print the sheets.` under its title.
   - Its button reads `Save and print`, with the print glyph. It is on by `Save key`'s own rule (`_toFix.isEmpty`).
   - The tap saves the key, opens the print window (`printQuiz`), then pops back to the Quiz screen.
   - A cancelled print keeps the key. The Quiz screen's print button prints later.
   - Without `thenPrint` (opened from the quiz), the screen is unchanged and keeps `Save key`.
3. **Back from the key without saving.** The quiz stays, with no key and not printed. The Quiz screen shows a snack
   bar. The key screen's own unsaved-answers prompt, if any, runs first, unchanged.
4. **Scan a key sheet.** The primary button stays `Create and print`, and printing comes first, as today. When the
   key camera opens, its card reads `Scan the key sheet` / `Fill in one printed sheet as the key, then scan it.`
   until the first photo.
5. **Set it later.** Unchanged: `Create and print`.
6. **A copy that keeps its key** (Duplicate with the same questions) has the key already. Its method row reads
   `Copied from {Quiz}` as today, and the button is `Create and print`.

### Copy

| Where | String |
|---|---|
| Primary, Type it in now | `Next: answer key` |
| Key screen line, then print | `Set the key, then print the sheets.` |
| Key screen button, then print | `Save and print` |
| Snack bar, back without a key | `{Math Quiz 4} is saved without a key. Set the key, then print, from the quiz.` |
| Key camera card, scan method | `Scan the key sheet` / `Fill in one printed sheet as the key, then scan it.` |

## 2. Classes on the quiz (#15)

### Decisions

1. **Add under Classes opens a class sheet** (`showPaperSheet`), not Edit quiz.
   - The eyebrow is the quiz name and the title is `Classes`, with one line under it.
   - Then come the class rows with ticks (the same `ClassChoice` rows as the form), a `New class` row, and `Cancel`
     and `Save`.
   - `Save` is on once the ticks differ from the quiz's and no blocking problem shows.
   - Saving calls `setQuizClasses` and nothing else. Edit quiz stays in the ⋮ menu.
2. **A class with sheets on the quiz** stays ticked and greyed, with `Has sheets, so it stays` in place of its
   student count. Tapping it does nothing (it is read as disabled).
3. **The ID-digits rule is quick wins §1, word for word.**
   - **With sheets out,** a newly ticked class whose IDs are too long shows the locked line, and Save is off.
   - **With no sheets yet,** ticking raises the quiz's digits and shows the muted raise note with a reprint hint.
     The new digits are saved with the classes.
   - **Over 12** shows the over-12 line and blocks.
4. **New class** opens New class. The class it makes comes back to the sheet ticked, and the ID rule runs on it.
5. **A class row with no sheets yet** shows `Not started`, the line `No sheets yet. Tap to scan.`, and the scan glyph
   in place of the chevron.
   - Tapping it opens `ScanScreen(quizId, classListId)` and makes that class the Scanning class at the foot.
   - A class with no students opens that class's page instead. Its line reads `No students yet. Tap to add them.`

### Copy

| Where | String |
|---|---|
| Sheet eyebrow / title / line | `{Math Quiz 4}` / `Classes` / `Tick the classes taking this quiz.` |
| Locked class | `Has sheets, so it stays` |
| Raise note, no sheets out | `ID digits go up to {12} to fit {Grade 8 Rizal}. Print the sheets again before you hand them out.` |
| New class row | `New class` |
| Buttons | `Cancel` · `Save` |
| Row with no sheets | `No sheets yet. Tap to scan.`; screen reader `{Grade 8 Narra}, not started. Scan this class, button` |
| Row with no students | `No students yet. Tap to add them.` |

### Edge cases

- **A class deleted while the sheet is open** drops out of the list, as in the form.
- **Unticking every class** is allowed. The quiz then has none. The Quiz screen's Classes section shows
  `No class yet` and the Add button.
- **A quiz with no classes at all and no class lists**: Add opens the sheet with only `New class`.

## 3. Results focus on the quiz

### Decisions

1. **Rows are numbered** with the student's class number.
   - It is the same number as in the Students tab: their place on the class list sorted by last name
     (`students_tab.dart:241,264`).
   - The number never changes with search, filter or sort.
   - A sheet with no matching student on the list shows `–` in place of a number.
2. **A scanned row opens this quiz's sheet.** It opens `StudentSheetScreen(quizId, sheetId)` for the try that counts
   (today it opens the summary, `results_screen.dart:354`). A row to check opens that sheet too, as today. The tries
   mark still opens the tries list.
3. **The summary is one tap away.** On the sheet screen, the person icon at the top right becomes an outlined button,
   `Summary`, with the person glyph, 48 high. It opens `StudentReportScreen`.
4. **A row with no sheet opens the mark sheet.**
   - The ⋮ button goes, because the whole row now opens the mark sheet.
   - The mark sheet gains a last row, `See summary`.
   - The row's right side shows its status pill: `Not scanned`, `Missed`, `Excused` or `Exempt`.
5. **Each row ends in its status.**
   - Scores show the big score, with `{90}% · Passed` or `· Below` under it, in the status colour.
   - With scores hidden, the row shows the status pill without the number. Passed and Below are hidden too: a row
     with a sheet shows a plain `✓ Scanned` in muted.
6. **The sheet screen's third figure.** When nothing is left to check, `To check 0` becomes `Result` with the
   Passed or Below pill.

### Copy

| Where | String |
|---|---|
| List header | `No.` · `Student, by {last name}` + chevron · `Score` |
| Sheet screen button | `Summary`; tooltip and screen reader `All quizzes of {Reyes, Ana}` |
| Mark sheet new row | `See summary` / `All of {Mia}'s quizzes` |
| Row, screen reader | `{4}. {Reyes, Ana}, ID {004217}. {18} of {20}, {90}%, passed. Opens the sheet` |
| Row, scores hidden | `✓ Scanned` |

## 4. The scanner guide

### Decisions

1. **Bigger.** The guide takes the box between the top row and the hint:
   - 16 from each side;
   - 72 from the top of the camera;
   - 64 above the camera's foot, where the hint pill sits.

   It is centred in that box at the sheet's aspect ratio. On a 640-high camera an A4 guide grows from 164 × 232 to
   272 × 384 (2.8 times the area). Phones shorter than 600 keep the same rule, so the guide grows there too.
2. **Its shape follows the quiz.** `CameraPane` gets `guide: GuideShape?` (`camera_pane.dart:84-102`), where
   `GuideShape` is an aspect ratio:
   - `scan_screen.dart:173` passes the quiz template's cut sheet: width over height of its `page`. Today that is A4
     210 × 297, Letter 215.9 × 279.4, 2 per page 210 × 148.5 (landscape), or 4 per page 105 × 148.5.
   - `key_screen.dart:572` passes the same for the key's quiz.
   - Scan anywhere passes null.
3. **The look.**
   - A 2 px white outline at 75%, with an 8 radius.
   - Four 16 px white squares at 85%, 8 in from the corners. They stand for the sheet's corner squares, the thing the
     hint asks for.
   - The camera outside the guide is dimmed with black at 28%.
4. **Scan anywhere: a neutral guide.**
   - Four corner brackets (36 arms, 3 px, white at 85%) over the whole box, with no dim and no aspect. The quiz is
     unknown, so no shape is promised.
   - After a quiz is read, the guide stays neutral for the session. A guide that jumped shape mid-stack would look like
     a fault.
5. **No tip.** The engine reads any angle by marker IDs (`pipeline.dart:60-104`). The landscape guide is a best fit,
   not a rule.
6. **The guide is a picture, not a gate.** Nothing about capture changes, and the gate's fixture tests pass unchanged.

### Copy

None new. The hints stay. The guide is `ExcludeSemantics`, as today.

## 5. Sort and filter (Students tab and Results)

### Decisions

1. **One filter control.** `All · To check · Missing` is a segmented track (the app's `soft` track, 48 high), and one
   of them is on at a time. Each shows its count.
   - The To check count is a small yellow badge while it is above 0.
   - This replaces the three look-alike chips (`students_tab.dart:75-79`, `results_screen.dart:197-199`).
   - In the Students tab, To check and Missing become exclusive (today they are two booleans).
2. **The sort lives in the column header.** (Replaced on 2026-12-06: tap a heading to sort. See "Owner's phone
   test", A.) The Student column header reads `Student, by last name` with a
   chevron, 48 high. Tapping it opens the `Sort students` sheet:
   - `Last name`, `First name` and `Student ID` everywhere;
   - `Score, lowest first` in Results while scores are shown.

   The choice lasts until the screen closes. If scores are hidden while the list is sorted by score, the sort goes
   back to last name.
3. **Numbers stay.** Sorting and filtering never renumber. See §3.1.
4. **A count line under a filtered or searched list:** `{1} of {4} students` with a `Show all` text button, which
   resets to All and clears the search.
5. **Search and Show scores stay as they are,** at 48 high.
6. **The right edge of the Students table fades** (36 px, `paper`) while more quiz columns lie off screen. It goes once
   the table is scrolled to its end. This comes from the flow walk (§8, F2).

### Copy

| Where | String |
|---|---|
| Filter track | `All {4}` · `To check {1}` · `Missing {3}`; screen reader `Show all students, {4}` · `Show only sheets to check, {1}` · `Show only students with no sheet, {3}` |
| Header | `Student, by last name` · `by first name` · `by ID` · `by score` |
| Sort sheet | title `Sort students`; `Last name` / `Cruz, Lim, Reyes, Tan` (the class's first four) · `First name` / `Ana, Ben, Cy, Dan` · `Student ID` / `Lowest first` · `Score` / `Lowest first, on this quiz` |
| Count line | `{1} of {4} students` · with a search `{1} of {4} students match` · button `Show all` |

## 6. Status colours

### Tokens (new `Palette` fields)

Each status has a word colour (`fg`), used for its text, glyph, outline and bar segment, and a fill (`soft`) for
pills. Contrast is WCAG 2.1, measured against `paper` (light `#FBFBF8`, dark `#151718`) and against the status's own
fill.

| Status | Token | Light fg / fill | fg on paper · on fill | Dark fg / fill | fg on paper · on fill |
|---|---|---|---|---|---|
| Passed | `passed`, `passedSoft` | `#1F6E45` / `#E2F0E6` | 6.0 · 5.3 | `#74D49B` / `#16301F` | 10.0 · 7.9 |
| Below | `red`, `dangerSoft` (both exist) | `#B3261E` / `#FBECEA` | 6.3 · 5.7 | `#FF8A7A` / `#3A2523` | 7.9 · 6.2 |
| Missed | `missed`, `missedSoft` | `#9C4600` / `#FBEADB` | 6.2 · 5.4 | `#D99A2B` / `#382814` | 7.4 · 5.8 |
| Excused | `excused`, `excusedSoft` | `#2C5DA8` / `#E4ECF8` | 6.3 · 5.5 | `#8FB6F5` / `#1C2940` | 8.7 · 7.1 |
| Exempt | `muted`, `exemptSoft` | `#5A5F65` / `#ECEDEA` | 6.2 · 5.5 | `#A3A7AB` / `#2A2D30` | 7.4 · 5.7 |
| To check | `needsYou`, `onNeedsYou` (exist) | `#1B1E21` on `#FFE14D` | 12.9 on fill | the same | 12.9 on fill |
| Done | `passed`, outline only | `#1F6E45` | 6.0 | `#74D49B` | 10.0 |
| Not on the list yet | `muted`, dashed `outline` | `#5A5F65` | 6.2 | `#A3A7AB` | 7.4 |
| Not scanned (bar track) | `hairline` (exists) | `#E3E5E1` | a track, never alone | `#2A2D30` | the same |

Seven new fields: `passed`, `passedSoft`, `missed`, `missedSoft`, `excused`, `excusedSoft` and `exemptSoft`.
`contrast_test.dart` asserts every fg is at least 4.5 on `paper` and on its fill, in both palettes. Bar segments are
at least 3:1 against `paper`. The one exception is yellow, which is always named in the legend beside it.

### Rules

1. **Colour is never the only sign.** Every pill has its word, Done and Passed add a check glyph, To check has its
   flag, and Not on the list yet has a dash and a dashed border. Legends name every colour.
2. **Where each applies:**
   - **Pills:** a tinted fill with the coloured word. Done is outlined. Not on the list yet and Not scanned (or Not
     started) are outlined in `outline`, with muted words; Not on the list yet is dashed.
   - **Students tab cells:** `Missed` in missed, and a Missed 0 as `0` in missed over `Missed`. `Excused` is in
     excused, `Exempt` in muted, and To check is the yellow tile, as today.
   - **Summary rows and Results rows:** the line under the score is in its status colour.
   - **Bars and legends:** passed segments are `passed` (was ink). Absent segments are `missed`: a segment of their
     own (was a gap) with the legend `{n} absent: counts as 0`. Below stays red, to check yellow and not scanned
     `hairline`.
   - **The Results score bands:** bands at or above the pass mark are `passed`, below are `red`.
   - **Excused and Exempt pills** (`MarkPill`) use their tokens.
3. **Numbers keep today's colours.** A passing score is ink and a score below pass is red. A Missed 0 is the missed
   colour. Colouring every passing number green would add no news: red already marks the exception.
4. **Scores hidden means no pass colour.** With Show scores off, a cell or row with a sheet shows ✓ in ink, never
   green or red. Colour must not give a hidden score away.
5. **Camera colours are unchanged.**

## 7. Settings: About, Privacy, Website and the version

### Decisions

1. **An `About` section at the foot of Settings**, after Your data, replaces the logo block.
   - First, the brand row: the logo, then `BubbleLibre` / `Version {1.2.0} ({14})`. It is not a button.
   - Then three `RuledRow`s, each with the open-in-browser glyph at the end:
     - `About BubbleLibre` → `https://bubblelibre.vercel.app/about`
     - `Privacy` → `https://bubblelibre.vercel.app/privacy`
     - `Website` → `https://bubblelibre.vercel.app/`

     These pages exist on the site today.
   - Then the lock line.
2. **Opening a page.** It uses `launchUrl(uri, mode: LaunchMode.externalApplication)`. The app keeps
   `INTERNET tools:node="remove"`, because the browser fetches the page, not the app.
   - The manifest's `<queries>` gains an `ACTION_VIEW` intent for `https` so `canLaunchUrl` works on Android 11+.
   - If `launchUrl` returns false or throws, a snack bar gives the address.
3. **The real version.** It comes from Android's `PackageManager` (`versionName` and `versionCode`) through a new
   method, `version`, on a new `bubblelibre/app` method channel in `MainActivity`. No package is added for it.
   - It is read once, by a Riverpod `FutureProvider`.
   - While loading, and on any platform without the channel (tests, iOS), it reads `Version {pubspec version}`.
     That version is passed in by the test harness. It is never empty.
   - If Phase 1 lands the real version first, this item reuses it and adds nothing.

### Copy

| Where | String |
|---|---|
| Section | `About` |
| Brand row | `BubbleLibre` / `Version {1.2.0} ({14})` |
| Rows | `About BubbleLibre` / `What it does and who makes it` · `Privacy` / `What the app keeps, and where` · `Website` / `bubblelibre.vercel.app` |
| Lock line | `These open in your browser. The app itself never goes online.` |
| Row, screen reader | `{Privacy}, opens in your browser` |
| No browser (snack bar) | `No browser could open it. Visit bubblelibre.vercel.app on any device.` |

## 8. The flow walk

The whole teacher flow, read from the goldens in `app/test/screens/goldens/`, in order: first run (`home_first_run`),
class (`new_class_screen`, `import_check_screen`, `class_students`), quiz (`new_quiz_screen*`), key (the key screen),
print (`quiz_screen`), scan (`scan_picker`, `scan_screen`, `scan_card_*`, `scan_hint_*`), check (`check_screen`,
`student_sheet_screen`), Results (`results_screen`, `mark_results`), gradebook (the `gradebook` branch boards), and
backup (`backup_sheet`, `home_backup_card`, `settings_backup`).

Frictions beyond items 1 to 7, ranked by how often a teacher meets them and how much they cost:

| # | Friction | Seen in | In this batch? |
|---|---|---|---|
| F1 | **Scan's class picker is huge.** Each class is a 300-high empty card, so with four classes the teacher scrolls to find theirs. A class with 0 students comes first | `scan_picker` | **Yes**: compact 72-high rows (dot, name, `{38} students · {5} scanned`, chevron). The last-scanned class comes first, the others A to Z. A class with no students goes last, muted, with `No students yet` |
| F2 | **The Students table hides quiz columns** past the right edge with no sign ("Qui…") | `class_students` | **Yes**: the right-edge fade (§5.6) |
| F3 | **"Set" on the quiz's Answer key tile** reads as a button ("Set it"), not a state | `quiz_screen` | **Yes**: the tile reads `Key set` / `No key yet`, with `No key yet` in `red` so it is seen before scanning |
| F4 | **The quiz header's "Scanning" pill** uses a half-circle glyph that looks like "half done" | `quiz_screen` | No: it is the class card's progress glyph elsewhere too. For a later pass |
| F5 | **After printing nothing says how many copies to make.** The footer says "prints 1 sheet", and the teacher must remember the class size | `new_quiz_screen` | No: the print window owns copies. Suggest a line on the Quiz screen in a later batch |
| F6 | **The dashboard's "Passed, by quiz" mini bars** are hard to read at 4 px | `class_students` | No: the dashboard needs its own pass |
| F7 | **The gradebook export is an icon only** in the class app bar | gradebook boards | No: the tooltip and the Settings row cover it. Revisit after the owner's phone test |
| F8 | **Settings' section headers are all caps**, unlike the rest of the app | `settings_screen` | No: house style for Settings. Leave it |

The flow integration test (plan, last tasks) walks the same path on the Realme. Whatever it finds becomes the batch's
closing task, as the roadmap says.

### Copy for F1 and F3

| Where | String |
|---|---|
| Scan picker row | `{Grade 8 Rizal}` / `{38} students · {5} scanned` (`none scanned yet`) |
| Scan picker, no students | `{Grade 8 Mabini}` / `No students yet`, muted. Tapping it opens the class |
| Quiz Answer key tile | `Key set` · `No key yet` (red) |

## Edge cases across the batch

- **Old data opens.** Nothing is stored by this batch except the quiz's classes and ID digits, which already exist.
  There is no schema change and no new pref; the sort choice is not saved.
- **Large text, 2×.**
  - The filter track's labels wrap to two lines inside the 48 track; the track grows.
  - The sort header wraps under `No.`.
  - The Results row's status pill moves under the name when the row is narrower than 320.
- **Dark theme.** Every new colour has its dark value (§6). The scroll fade uses `paper`, so it matches either theme.
- **TalkBack.** Each red problem is a live region the first time it shows after a tap, so the reason is heard. The
  footer summary is not live, to avoid hearing it twice.
- **Landscape phone.** The app is portrait-only today. Nothing changes.

## Questions for the owner

1. **Passing scores in the Students table.** The design keeps them ink and colours only the words, pills and bars
   (§6.3). Do you want passing numbers green too?
2. **Buttons stay on.** The design turns Create back on and shows every problem on tap (§1.5). This replaces the
   quick-wins rule that greyed Create out for the ID problem; the red line and the fix stay. Agreed?
3. **A class with no sheets opens the camera** (§2.5). The other choice was to open Results for that class with
   every student under Not scanned. Is the camera right?
4. **A Results row with several tries opens the try that counts** (§3.2). Is that right, or should it open the tries
   list?
5. **A Guide row.** The site has `/guide`. Add `How to use` → `/guide` to the About section?
6. **The sort choice** lasts only while the screen is open. Should the app remember it per class?
7. **The scan guide dims the camera outside the sheet** (28% black). Fine in a dim classroom, or should it not dim?

## Owner's answers (2026-12-05)

1. **Passing scores** in the Students table stay ink, as designed. Only Below is red.
2. **The sort choice** lasts only while the screen is open; it is not remembered per class.
3. **The designer's other proposals are accepted:**
   - the buttons stay on, and a tap shows every problem;
   - a class row with no sheets opens the camera;
   - a Results row with several tries opens the try that counts;
   - a "How to use" row opens the website's /guide;
   - the scan guide dims the camera outside the sheet by 28%.
4. **Added by the owner:** Settings names the two Excel files plainly, in separate groups.
   - Backup: "Back up everything", with the line "To restore on a new phone. Includes sheet photos."
   - Reports: "Export gradebook", with the line "Scores for school forms. Can't be restored."
   - This lands after the gradebook branch (PR #13) is merged, in the Settings task.

## Owner's decision, 2026-12-05: "Not scanned" until Done, everywhere
Before a quiz is Done for the class, a student with no sheet reads **"Not scanned"** on every screen:
- the class Students tab cell and its legend;
- the student summary;
- Results (already done in 8583c90);
- the gradebook export;
- the report card.

The same student reads **"Missed"** (counts as 0) only once the quiz is Done. The legend and notes follow this.

Change it at the root (`report.dart` and its callers) in Task 8, without changing the numbers: "Quizzes taken N of M" and every average stay as today. Only the word and its status token change.

## §7 addendum, 2026-12-06: Help and support (the owner's decisions of 2026-12-05)

Boards: `SettingsAbout` / `SettingsAboutDark` (updated) and `SupportScreen` / `SupportScreenDark` (new). This adds
to §7 and drops nothing from it. The app still keeps no INTERNET permission: every link opens in another app.

### Decisions

1. **The foot of Settings, in order:**
   - **Your data** (`Back up everything`, then Restore) and **Reports** (`Export gradebook`), as in the owner's
     answer 4 above. Unchanged.
   - **Help and support**, three `RuledRow`s:
     - `Support BubbleLibre` pushes the in-app Support screen. It ends in a chevron, because it stays in the app.
     - `Report a problem` opens `https://bubblelibre.vercel.app/contact?v={version}`, with the open-in-browser glyph.
     - `Message the developer` opens `https://m.me/tumaobmaxjr`, with the open-in-browser glyph.
   - **About**: §7 plus the owner's answer 3. First the brand row, then `How to use` (`/guide`), About BubbleLibre,
     Privacy and Website, then the lock line.
2. **The privacy warning is the subtitle** of Report a problem and Message the developer.
   - It is the owner's sentence, in `ink` (not `muted`), after a 14 shield glyph.
   - It is read at the moment of the tap and adds no step. There is no confirm sheet.
   - The website's contact form repeats it; Messenger cannot.
3. **The version in Report a problem.**
   - `{version}` is the version provider's value (§7.3) as `{versionName}+{versionCode}`, e.g. `1.2.0+14`. While it
     loads, it is the pubspec version, so it is never empty.
   - The URL is `Uri.https('bubblelibre.vercel.app', '/contact', {'v': version})`, which gives
     `https://bubblelibre.vercel.app/contact?v=1.2.0%2B14`.
   - Nothing else is added: no name, class, quiz, device or locale.
4. **Opening a link** follows §7.2 on every row: `launchUrl(uri, mode: LaunchMode.externalApplication)`, and `false`
   or an exception shows a snack bar.
   - `m.me` is an `https` link, so the `<queries>` entry of §7.2 covers it. The manifest gains nothing more.
   - With Messenger installed, Android opens the link in Messenger. Without it, the browser opens Messenger on the
     web. The app doesn't check which.
5. **The Support screen** is a `TitledPage` (back arrow, `Support BubbleLibre`). It scrolls, and works offline.
   - The intro.
   - **The card:** `assets/support/maribank-card.png`, the owner's MariBank QR Ph card (558 × 781).
     - It sits on a white (`#FFFFFF`) panel in both themes: radius 16, padding 16.
     - The panel has a `hair` border in light and a `line` border in dark.
   - `Scan with GCash, Maya or any bank app.`, centred and muted.
   - The official-QR line, on a `soft` panel with the shield glyph.
   - *(Superseded 2026-12-06: the eyebrow, the rows and the link below follow "Support screen copy, owner's final".)*
     The eyebrow `What support pays for`, then three rows that are not buttons: icon tile, title and subtitle, with
     nothing at the end.
   - A `RuledRow`, `See our supporters`, which opens `/support`, with the open-in-browser glyph.
   - The closing line.

   The supporters list lives only on the website; the app never shows a supporter's name. Max may be named on this
   screen. A new QR needs an app update.
6. **The QR stays scannable by another phone.**
   - **The quiet zone.** The QR is 53 modules across 507 of the card's 558 px, so a module is about 9.6 px. The
     card's own white edge is 24 px, about 2.5 modules. The 16 white padding brings it past the 4 modules the QR
     standard asks for: about 5.4 modules on a 390 phone and 6 on a 320 phone, in both themes.
   - **The size.** The card is `min(screen width − 40 − 32, 320)` wide and keeps its aspect ratio.
     - On a 390 phone the QR is about 290 wide, with a module of about 5.5.
     - On a 320 phone it is about 225 (3.6 cm), with a module of about 4.3.
     - The card ignores the text scale, and nothing crops or covers it.
   - **Brightness is left alone.** Black on white scans at normal brightness. Forcing it up needs a plugin or
     another channel, which this batch doesn't add. The device check scans it in dark theme at the phone's own
     brightness.
   - **Checked by the designer:**
     - The asset decodes with OpenCV at full size, a half and a third.
     - The 1× renders of both boards decode too.
     - The payload is a QR Ph P2P code: it starts `000201` and holds `com.p2pqrpay`.
     - Its sha256 is `bb09580b97591bc2af92c089a1de75d3727100e7d3d9550f197424f25445ab04` (Task 13: the orange slivers outside the card's rounded corners painted white, 223
       pixels; the card and its payload unchanged).
   - **The screen reader** reads the card as
     `MariBank QR Ph code for Max Tumaob Jr. Scan it with GCash, Maya or a bank app.`
7. **New glyphs** in `BoardIcons`, drawn like the rest (24 grid, stroke 2, round ends):
   - `heart`, `chat`, `book`, `globe`, `phone` and `cloud`;
   - `external`, the open-in-browser glyph, if §7 hasn't added it yet.

   `flag`, `shield`, `printer`, `people` and `lock` exist already.

### Copy

| Where | String |
|---|---|
| Settings, section | `Help and support` |
| ~~Row~~ | ~~`Support BubbleLibre` / `Ways to give, and what it pays for`~~ *(superseded 2026-12-06, see below)* |
| Row | `Report a problem` / `Don't send student names or photos of real sheets.` |
| Row | `Message the developer` / `Don't send student names or photos of real sheets.` |
| Row, About | `How to use` / `Make, print, scan and check a quiz` |
| Screen reader, Support row | `Support BubbleLibre, opens a screen` |
| Screen reader, Report row | `Report a problem, opens the website's form in your browser. Don't send student names or photos of real sheets.` |
| Screen reader, Message row | `Message the developer, Max, on Messenger. Don't send student names or photos of real sheets.` |
| Snack bar, every website link | `No browser could open it. Visit bubblelibre.vercel.app on any device.` (§7, unchanged) |
| Snack bar, Messenger | `Nothing could open Messenger. Message Max at m.me/tumaobmaxjr from any device.` |
| Support, title | `Support BubbleLibre` |
| ~~Support, intro~~ | ~~`BubbleLibre is free and has no ads. If it saves you time, you can help Max keep it going.`~~ *(superseded 2026-12-06, see below)* |
| ~~Support, under the card~~ | ~~`Scan with GCash, Maya or any bank app.`~~ *(superseded 2026-12-06, see below)* |
| Support, official line | `The only official QR is in this app and on our website.` |
| ~~Support, eyebrow~~ | ~~`What support pays for`~~ *(superseded 2026-12-06, see below)* |
| ~~Support, rows~~ | ~~`Printing tests` / `Paper and ink to try every new sheet` · `Phones to test on` / `The low-cost phones many teachers use` · `Hosting` / `The website and the app downloads`~~ *(superseded 2026-12-06, see below)* |
| ~~Support, link~~ | ~~`See our supporters` / `bubblelibre.vercel.app/support`~~ *(superseded 2026-12-06, see below)* |
| ~~Support, closing line~~ | ~~`The app stays free whether you give or not. Thank you for using it.`~~ *(superseded 2026-12-06, see below)* |

### URLs

| Row | URL, exactly |
|---|---|
| How to use | `https://bubblelibre.vercel.app/guide` |
| About BubbleLibre | `https://bubblelibre.vercel.app/about` |
| Privacy | `https://bubblelibre.vercel.app/privacy` |
| Website | `https://bubblelibre.vercel.app/` |
| Report a problem | `https://bubblelibre.vercel.app/contact?v={version}`, e.g. `https://bubblelibre.vercel.app/contact?v=1.2.0%2B14` |
| Message the developer | `https://m.me/tumaobmaxjr` |
| ~~See our supporters~~ | ~~`https://bubblelibre.vercel.app/support`~~ *(superseded 2026-12-06, see below)* |

### Edge cases

- **No browser.** `launchUrl` returns false or throws, and the website snack bar shows. Nothing else changes, and
  nothing throws.
- **Messenger not installed.** The browser opens m.me, which offers Messenger on the web. This is not an error.
- **Neither Messenger nor a browser.** The Messenger snack bar shows, with the address to use from another device.
- **A failed launch** on any row, the Support screen's Message the developer included, shows its snack bar on the screen that was tapped.
  The Support screen stays open.
- **The version still loading** when Report a problem is tapped: the pubspec version goes in `v`.
- **No signal.** The Support screen is all in the app. Only the links need the network, and they open in another app.
- **Dark theme.** The card's panel stays white, and the QR is never inverted.
- **Large text, 2×.** The warning subtitles wrap to three lines and the rows grow. The card doesn't scale with text.
- **A small phone, 320 wide.** The card is 248 wide, and the QR about 225.

## Support screen copy, owner's final, 2026-12-06 (replaces the Support rows of the §7 addendum copy table)

Boards: `SupportScreen` / `SupportScreenDark` and the Support row of `SettingsAbout` / `SettingsAboutDark`, updated.

| Where | String |
|---|---|
| Settings row | `Support BubbleLibre` / `Buy me a coffee` |
| Support, intro | `BubbleLibre is free, has no ads, and never will. It's made by one developer, Max. If it saves you time, buy him a coffee.` |
| Support, under the card | `Scan with GCash, Maya or any bank app. Every coffee counts.` |
| Support, official line | `The only official QR is in this app and on our website.` (unchanged) |
| Support, eyebrow | `Where your support goes` |
| Support, items (title only, no subtitles) | `Maintenance` · `Fixing bugs` · `New features` · `Coffee` |
| Support, supporters block, title | `Supporters` |
| Support, supporters block, text | `To see our supporters, or to be named as one, message the developer. You're welcome whether you gave or not.` |
| Support, supporters block, link | `Message the developer` → `https://m.me/tumaobmaxjr` (open-in-browser glyph; same launcher and snack bar as the Settings row) |
| Support, supporters block, link subtitle | `Don't send student names or photos of real sheets.` (shield glyph, `ink`; the same warning as every Messenger link) |
| Support, closing | `The app stays free whether you give or not. Thank you for trusting it with your class.` |

- **The old `See our supporters` link to `/support` is removed from the app.** The supporters are seen by messaging
  the developer. The app links to no `/support` page, and never shows a supporter's name.
- **No Tagalog words in the app.**
- **The items** are four rows that are not buttons: a 36 icon tile (`soft`, radius 10) and the title in 17, nothing at
  the end, a `hair` rule between them. Glyphs, new in `BoardIcons` and drawn like the rest: `wrench` (Maintenance),
  `bug` (Fixing bugs), `sparkle` (New features) and `coffee` (Coffee). `phone` and `cloud` are no longer needed.
- **The Supporters block** follows the items after a `hair` rule: the title `Supporters` in 17 bold, the text in 14
  `muted`, then a `RuledRow`: the `chat` tile, `Message the developer` with the privacy warning as its subtitle
  (the 14 shield glyph and `Don't send student names or photos of real sheets.` in `ink`, as on the Settings row: the
  owner's rule is that the warning goes on every Messenger link), and the open-in-browser glyph. Its screen reader
  label is the Settings row's: `Message the developer, Max, on Messenger. Don't send student names or photos of real
  sheets.` It is the Settings
  row's launch: `https://m.me/tumaobmaxjr`, and on failure the Messenger snack bar
  (`Nothing could open Messenger. Message Max at m.me/tumaobmaxjr from any device.`). The Support screen stays open.
- **The URLs the Support screen opens:** only `https://m.me/tumaobmaxjr`.

## Owner's phone test, 2026-12-06

The owner tested the batch on the Realme (PR #17) and asked for three changes. Each replaces part of an earlier
section, named below; everything else there stands.

| Board | Shows |
|---|---|
| `SortHeaders` / `SortHeadersDark` | Before (today's sort header and sheet). Every sortable heading with its arrow, faint unless sorted by it. The Students tab sorted by Student; by Quiz 2, lowest then highest first; Student Z to A; scores hidden. Results by Student and by Score. What TalkBack says |
| `NotePanel` / `NotePanelDark` | The printed panel before and after, full page and half page (real renders of `test-info.pdf` and `test-half.pdf`, the after made by taking out the caption rows). What does not move |
| `SimpleProblems` / `SimpleProblemsDark` | Before (New quiz with two problems, New class). After: New quiz with two problems after a tap, the ID rule before a tap, New class with two problems |

### A. Sort by tapping a column heading (replaces §5.2 and the sort sheet)

The owner: "sorting should just be a click on the column header, with few words", like folders in a file explorer.

1. **The headings are the sort.** Tap a heading to sort by it; tap the same heading again to reverse. A new heading
   always starts A to Z, or lowest first.
   - **Students tab:** `Student`, and each quiz column while scores are shown.
   - **Results:** `Student`, and `Score` while scores are shown.
   - **No.** is part of the Student button: a student's number is their place by last name, so sorting by No. and by
     Student is the same order. The two headings make one 48-high target (No. alone is 28 wide, too narrow to tap).
   - With scores hidden, the quiz headings and `Score` are plain text, not buttons: a score order would tell passed
     from below.
2. **The arrows.** Every heading that sorts shows a 14 arrow after its text, so the teacher sees at a glance that
   tapping it sorts, as in a file explorer.
   - The heading the list is sorted by is `ink`, 12/800, with an `ink` arrow (stroke 2.6, `BoardIcons.arrowUp`,
     new, and the existing `arrowDown`). Up is A to Z or lowest first; down is Z to A or highest first.
   - Every other sortable heading is `muted`, 12/700, with a faint up-down arrow: `BoardIcons.arrowUpDown`, new,
     `muted`, stroke 2.2.
   - A heading that does not sort (scores hidden) has no arrow.
   - The arrow is part of the heading's button: tapping the heading or its arrow does the same thing. TalkBack does
     not read it; the copy below already says the order.
   - No other words: `Student, by last name` and the chevron go.

   *2026-12-06, the owner on the boards:* "how about just an arrow, to sort?" They accept that the first-name and
   Student ID sorts go (5 below). Read as: an arrow on every sortable heading, not only the sorted one.
3. **The screen opens sorted by Student, A to Z** (by last name, as today), so the arrow shows on Student from the
   start.
4. **The rules already decided stay:**
   - The sort lasts only while the screen is open.
   - Hiding scores while sorted by a score column goes back to Student, A to Z.
   - Rows keep their class number, whatever the order.
   - Rows with no name (not on the list) and rows with no score on the sorted column (To check, Not scanned,
     Excused, Exempt) go last, in No. order, in both directions. A Missed shows 0, so it sorts as 0.
   - Ties keep No. order.
5. **The sorts by first name and by Student ID go**, with the `Sort students` sheet. A teacher finds one student with
   the search, which matches names and IDs.
6. **Targets.** Every heading button is 48 high and at least 48 wide (a quiz column is 60; Results' `Score` gets
   `minWidth: 48`). The large-text layout keeps No. on its own line above Student, and both stay one button.
7. **Long press on a quiz heading** still shows its full name, as today.

#### Copy

| Where | String |
|---|---|
| Headings | `No.` · `Student` · `Score` · the quiz's short name (unchanged) |
| Screen reader, Student | label `Student, sorted A to Z` · `Student, sorted Z to A` · `Student` (not sorted by it); tap hint `sort Z to A` · `sort A to Z` · `sort A to Z` |
| Screen reader, Results' Score | label `Score, sorted lowest first` · `Score, sorted highest first` · `Score`; tap hint `sort highest first` · `sort lowest first` · `sort lowest first` |
| Screen reader, a quiz column | label `{full quiz name}, sorted lowest score first` · `{full quiz name}, sorted highest score first` · `{full quiz name}`; tap hint `sort highest first` · `sort lowest first` · `sort by score, lowest first` |
| Screen reader, a heading with scores hidden | its name only (`Score`, `{full quiz name}`), not a button |

The tap hint goes in `Semantics.onTapHint`, so TalkBack says "Double tap to sort Z to A": the owner's "Tap to sort
Z to A" in Android's own words.

### B. The note prints without "From your teacher" (replaces the caption in AS10 and the half-page panel)

The owner: "On the instructions, please remove 'From your teacher'."

1. **The panel is the bar and the note.** The `FROM YOUR TEACHER` caption and its person glyph go from both panels.
   The note, its font and size, its width and the black bar at the left stay.
2. **Full page: the panel is 5.2 mm shorter.** The first note line starts at the panel top (42 mm), where the caption
   was. The bar is `lines × 4.82 mm` tall (was `5.2 + lines × 4.82`). The 3.5 mm gap and the MARK legend follow, so
   the legend and `Dark pencil · one per row` move up 5.2 mm.
3. **Half page: the panel is 6.1 mm shorter with one line, 3.2 mm with two.** The first line starts at the panel top
   (37 mm), where the caption was. The bar is `lines × 2.9 mm` (was 9.0 mm whatever the lines). The 0.2 mm gap and
   the legend follow. The panel ends at 44.9 mm (one line) or 47.8 mm (two), inside the 51 mm limit (was 51.0).
4. **A blank note is unchanged:** no bar, the legend at the panel top, as today.

**The reading engine.** Nothing it reads changes:
- **The template** does not hold the note or the panel. `layoutSheet` returns the same template with or without a
  note (`pdf_test.dart`, "details on the sheet leave the layout"), and the Python layout has no note at all.
- **Markers and bubbles** do not move. The engine reads by template, so every quiz, old or new, reads as before.
- **The fit does not change.** `halfNoteFits`, `halfNoteLimit` (60) and the full page's 160 limit depend only on the
  panel's width (`right − panelX − 2.65 mm`) and the two-line rule, and neither changes. The note's size range
  (2.2 to 2.0 mm cap on the half page, 9.75 pt on the full page) is unchanged.
- **Only ink moves:** the panel's rect in `newInkMm` gets shorter, and the legend's rects move up. Moving up takes
  them further from the bubbles, which start at 124 mm on the full page and below the 55 mm section title on the half.

#### Copy

| Where | String |
|---|---|
| Printed panel | the note only; no caption |
| Code comment, `quiz_form.dart:154` | `/// Printed on the sheet beside the ID block, above the MARK legend; kept in the quiz spec, left out when blank.` |

### C. Simple problem marks, on every form (replaces §1.4 and the footer copy of §1)

The owner: "The indication when something is missing, like when making a quiz, please make it simple. Too much is
shown." Today one problem is said four ways: a red label with a glyph, a red border, a red reason with a glyph, and a
footer that names every field.

1. **One pattern: a red border, and one short reason under the field.**
   - The field (or box) gets the red border, as today (`withProblem`; the Classes box and the hex field too).
   - One reason line under it: 14/700 `red`, no glyph, 6 above it (`FieldProblem`).
   - **The label stays as it is:** `muted`, no glyph. It still carries the reason for TalkBack (below).
   - A field whose grey helper says the same as the reason hides the helper while the reason shows: the custom pass
     mark's `Any number from 1 to 100`.
2. **The footer only counts, and only after a tap.**
   - Before a tap, the footer shows its usual summary, never a problem. The ID rule, an over-long note and a bad hex
     colour already show their reason under their field at once, so the footer no longer repeats them
     (`new_quiz_screen.dart:192`, `edit_quiz_screen.dart:299`, `new_class_screen.dart:408`).
   - After a tap with problems: `Fix 1 thing.` or `Fix {2} things.`, 14/700 `red`, no glyph, in place of the
     summary. The tap has scrolled to the first problem; the count says whether there is more below it.
3. **The ID line under Classes** keeps its words and its `Use {12} digits` fix, without the glyph. The class sheet on
   the Quiz screen (`class_picker_sheet.dart:181`) shows it the same way.
4. **Every form:** New quiz, Edit quiz, New class and Edit class. The sections editor's line
   (`sections_editor_screen.dart:84`) is a footer line, not a field problem, and keeps `FormError`.

**The hard rules stay:**
- A problem is never silent: each one shows its reason under its field, and the footer counts them after a tap.
- Colour is never the only sign: the reason is words, and the count is words.
- TalkBack reads the reason: the field reads `{label}, {reason}` (as today), and the reason line is a live region,
  announced when it appears.
- Tapping Create, Next, Save, Save draft, Import Excel or Type names with a problem still saves nothing, scrolls to
  the first problem and puts the cursor in its field.

#### Copy

| Where | String |
|---|---|
| Footer, after a tap with problems | `Fix 1 thing.` · `Fix {2} things.` (was `Fix {2} things above: {Quiz name}, {Pass mark}.`) |
| Reasons | unchanged: `Give the quiz a name.` · `Type a number from 1 to 100.` · the `countError` text · `Shorten it to {60} characters to fit {2} per page.` · the ID line · `Give the class a name.` · `Type a colour like #1F8F8F.` |
| Screen reader, a field with a problem | `{label}, {reason}` (unchanged) |

### Questions for the owner

- **Sorting by first name or by ID goes.** The search finds a student by name or ID. If a teacher needs the list in
  ID order (to match an ID-ordered printout), a tap on an `ID` heading could come back later.
