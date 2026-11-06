# BubbleLibre: canvas fidelity audit, exam-flow boards

Boards: Main, Quiz, Scan, ScanAny, ScanMovedQuiz, ScanMovedClass, ScanAsks, ScanProblems, MovedSheets, Results, ScannedSheet, AnswerKey, QuizMenu, EditQuiz, EditQuizConfirm, DeleteQuiz, NewQuiz, NewQuizOpen, QuizSections.

Checked against canvas version `1793971656-a6aa` and branch `tumaobmaxjr/scan-anywhere` at `0e1cb48`.

**Evidence.** Each item comes from the board HTML plus the Dart code. Goldens viewed: quizzes_screen, quiz_screen, quiz_screen_options, quiz_screen_delete, scan_screen, scan_picker, results_screen, edit_quiz_screen, new_quiz_screen, sections_screen, check_screen. Items tagged `(code)` have no image of that state and are from code only.

**Golden limits.**
- Goldens are 360 wide; boards are 390.
- `results_screen.png` was last changed on 11-04, before the hidden-scores work, and shows the scores-on state.
- `scan_screen.png` was last changed before the latest `scan_cards.dart` commit.
- I did not run the app or the tests, and I did not see the phone.
- Back buttons never appear in goldens, because the test routes are roots.

Line format: `category · severity · effort · file:line · what · Board → App · Fix`.
Severity: S1 teacher notices or the flow differs; S2 clear visual difference; S3 polish. Effort: S, M, L.
All file paths are under `app/lib/`.

---

## Shared root causes (fix these first)

Each is counted once here and only referenced from the screens below.

- B · **S1** · S · `widgets/scan_cards.dart:343,397`, `screens/quizzes_screen.dart:182` · R1 Yellow used as a surface. Board: yellow only on a 40px icon disc or small pill; cards are #FBFBF8 on camera and #F2F3F0 on Home → App: whole card is yellow. Fix: `_Shell` background always `p.paper` and text `p.ink`, delete `attention` colouring; Home card `p.soft`, remove the forced-light `Theme` at `quizzes_screen.dart:90-91`.
- B · **S2** · M · no shared widget; `quizzes_screen.dart:121,143`, `quiz_screen.dart:258`, `results_screen.dart:306-307` · R2 No status pill. Board: outlined pill, height 26, padding 0 9, radius 999, 12/800, icon 14, gap 5, border #C9CCD0 (Moved here and Removed #5A5F65) → App: bare grey text or nothing. Fix: add `widgets/status_pill.dart`; use it for Scanning, Not started, Not printed, Done, No key, Moved here, Removed.
- B · **S2** · S · `widgets/highlight.dart:15-17` · R3 Yellow pill shape. Board: radius 999, height 26, padding 0 9, 12/800, flag icon 14 → App: radius 6, padding 8/4, no icon option. Fix: change `Highlight` to that pill, with an optional `icon`.
- B · **S2** · M · `home_shell.dart:67`, `quiz_screen.dart:358,418`, `quizzes_screen.dart:259`, `quiz_options_sheet.dart:56`, `key_screen.dart:157` · R4 Icon set. Board: hand-drawn 24 box, stroke 2, round caps; scan = four corner brackets and one line; key is diagonal; choices = three dots with the middle filled; simple gear; simple torch; check in a circle → App: Material `document_scanner_outlined` (a document inside brackets), `vpn_key_outlined`, `spellcheck`, `settings_outlined`, `flashlight_*`, `check`. Fix: no SVG package is installed, so add `widgets/board_icons.dart`, a `CustomPainter` copying the board paths for scan, key, choices, gear, torch, flag, circle-check, doc, people, list; replace the calls.
- B · **S2** · S · `home_shell.dart:66`, `quiz_screen.dart:357` · R5 Scan button glyph colour. Board: #FFE14D on #1B1E21 → App: paper white (the Home card alone is right). Fix: `foregroundColor: p.needsYou` at both.
- B · **S2** · M · `widgets/ruled.dart:41`, `widgets/page.dart:29,48,58,81`, `widgets/quiz_form.dart:300,317,462`, `quizzes_screen.dart:73,104,180`, `quiz_screen.dart:149,188,206,218,283,315`, `results_screen.dart:105-131,165,228` · R6 Side gutter. Board: 20 → App: 18 nearly everywhere (only `key_screen.dart` uses 20). Fix: `const gutter = 20.0` in `theme.dart`, replace the literals, regenerate goldens.
- B · **S2** · S · `theme.dart:108` (no `actionIconTheme`) · R7 Back icon, `(code)`. Board: bare chevron on every pushed screen → App: Android's `arrow_back`, with a shaft. Fix: `actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_ios_new, size: 20))`; also use it for Sections at `sections_editor_screen.dart:78`.
- B · **S2** · S · `widgets/class_dot.dart:8,9,12` · R8 Class palette. Board: Clay #6E5BD0, Amber #2A9FC0, Rose #7B5A43 → App: #D0663B, #C99A1E, #CC4F7A. Orange and yellow-brown dots show in goldens and blur into the red and yellow signals. Fix: change the three values. Classes with a stored old hex keep it, because `isClassColor` accepts any hex; no migration needed.
- B · **S2** · S · `widgets/delete_quiz_sheet.dart:78`, `screens/edit_quiz_screen.dart:178,188,189`, `screens/student_report_screen.dart:41,62`, `sheet/report_card_pdf.dart:25,55`, `screens/settings_screen.dart:260` · R9 Wording. Board: "student summary" → App: "report card". Fix: replace the visible strings; no data change.
- B · **S2** · S · `widgets/quiz_form.dart:461` · R10 Form density. Board: 12 to 14 between fields, 10 between rows → App: 22 default, with labelled blocks. Fix: count 14, pass mark 12, choices 14, Mix row 14, each following row 10.
- B · **S3** · S · `theme.dart:98` · R11 Figures. Board: proportional digits → App: tabular on every string, so "8" and "20" look wide in headings and class names. Fix: remove `tabularFigures` from `sheetText`; keep it only on the Results score text if the scores need to line up.
- B · **S3** · S · `widgets/page.dart:36`, `results_screen.dart:108` · R12 Title tracking. Board: -0.02em = -0.6 at 30 → App: -0.3. Fix: `-0.6`.
- B · **S3** · S · `widgets/quiz_form.dart:246` · R13 Step buttons. Board: drawn 44 → App: drawn 48. Fix: `fixedSize: 44` with `tapTargetSize: padded`, which keeps the 48 tap area.
- B · **S3** · S · `widgets/ruled.dart:43`; chevrons at `quizzes_screen.dart:122`, `quiz_screen.dart:155` · R14 Row geometry. Board: row gap 14 on Home, 12 on Quiz and Results; chevron 17 → App: gap 10, chevron 18. Fix: add a `gap` argument to `RuledRow`; chevron 17.
- B · **S3** · S · `theme.dart:30,86` · R15 Two tokens. Board: ink on yellow #1B1E21, camera #0E1012 → App: #1A1A1A, #0D0F10. Fix: change both values. A new token for the delete tile (#FBECEA) is covered under Quiz options.
- B · **S3** · S · `widgets/page.dart:41`, default `AppBar` · R16 Header icon position, `(code)`. Board: 48 box inset 12, icon centre 36 from the edge → App: centre 28 on the left, 30 on the right. Fix: `leadingWidth: 60` with leading padding 12; trailing `SizedBox(width: 12)`.

**Verified as matching, so no action:** palette values paper, ink, muted, hairline, outline, soft, red, needsYou and note all equal the board; the font is the same; the default line height is the same (the font's own normal is 1.3, equal to `sheetText`'s 1.3); the bottom sheet's radius 22 and 40×4 handle; the note box; eyebrow tracking 0.06em; field label 14/700.

---

## Scanner cards (ScanProblems, ScanAsks, ScanMovedQuiz, ScanMovedClass, Scan, ScanAny)

Uses R1, R4, R15. The only image is the Check Q card; everything else here is `(code)`.

- A · **S1** · S · `screens/scan_screen.dart:166` · Any-quiz scanner has no "to check" pill. Board ScanAny: yellow "1 to check", right of shutter → App: `trailing: null`. Fix: count open flags on sheets saved this visit; show the pill; open Results for the newest such sheet's quiz and class (see D).
- A · **S1** · S · `widgets/scan_cards.dart:88-133,188-194` · Problem cards have no icon disc. Board: 40 disc, gap 12; yellow with triangle (Can't read), person (No ID), two people (Unknown ID); #23262A with white copy glyph (Already scanned) → App: no `leading`. Fix: add a `_disc(icon, bg, fg)` and pass it as `leading`.
- A · **S2** · S · `scan_cards.dart:51-59` · Check card has no flag disc and no chevron. Board: yellow disc with flag, chevron 17 → App: neither. Fix: `leading: _disc(flag)`, `trailing: chevron`.
- A · **S2** · S · `scan_cards.dart:402-410` · Moved band has no arrow. Board: arrow 20, gap 10 → App: text only. Fix: add `Row` with arrow.
- A · **S2** · S · `scan_screen.dart:215` · "2 moved" pill has no arrow. Board: arrow 18, gap 6 → App: text only. Fix: add it.
- A · **S2** · S · `scan_cards.dart:70,84` · Moved card has no rule above the student block. Board: 1px #E3E5E1, margin and padding 11 → App: none. Fix: render `extra` and `trailing` in their own bordered row beneath the title and line.
- A · **S2** · S · `scan_cards.dart:70`, `scan_cards.dart:77` · Moved cards have no class dots. Board: 10 dot before the class (another quiz), 14 dot before "Saved to [class]" (another class) → App: no dots. Fix: add `ClassDot` to both.
- B · **S1** · S · `scan_screen.dart:308-311` · To-check pill wording. Board: flag and "3 to check", 16/800, padding 0 18 → App: flag and "3", 18/800. Fix: `'$toCheck to check'`, 16/800, padding 18.
- B · **S1** · S · `scan_cards.dart:389`, `:306` · Answer buttons. Board: equal width (`flex:1`), 44 high, 15/700 → App: content width in a `Wrap`, 48, 16/700. Fix: two options in a `Row` of `Expanded`; a third or more stack full width; draw 44 with padded tap target; 15/700.
- B · **S1** · S · `scan_cards.dart:144` · "All of this stack" button. Board: full width below the two class buttons, gap 6 → App: wraps with content width. Fix: a separate full-width row.
- B · **S2** · S · `scan_cards.dart:363` · Body line size. Board: 13, line height 1.4 (ask and problem), 14 (moved), 12 (saved) → App: 15 everywhere, and on the ink colour when yellow. Fix: add a `lineSize` argument; always muted.
- B · **S2** · S · `scan_cards.dart:361` · Moved title. Board: 21/800, line height 1.2 → App: 17/800 from the shared title. Fix: `titleSize: 21` on moved cards.
- B · **S2** · S · `scan_cards.dart:405-408` · Moved band size. Board: padding 11/16, 15/800, #1B1E21 → App: 8/16, 13/800, camera black. Fix: those values, `p.ink` in light form.
- B · **S2** · S · `scan_cards.dart:67-70,81-84`, `:226` · Moved student block. Board: name 15/800, detail 13, answers 20/800 → App: name 15/700, detail 12, answers 22/800. Fix: those values.
- B · **S2** · S · `scan_cards.dart:39` · Any-quiz saved card. Board: name; quiz 14/700; dot and class 13 muted (three lines) → App: one line "quiz · class" at 15, no dot. Fix: three lines via `extra`.
- B · **S2** · S · `scan_screen.dart:257` · Progress fill. Board: #FBFBF8 → App: yellow. Fix: `color: Colors.white`. Yellow is reserved for "needs you".
- B · **S2** · S · `scan_cards.dart:49` · No-key card button. Board: filled black, full width → App: outlined, content width. Fix: `filled: true` and full width.
- B · **S2** · S · `scan_cards.dart:44` · No-key card has a tick. Board: no icon → App: tick disc. Fix: remove `leading`.
- B · **S2** · S · `scan_cards.dart:53-57` · Check card text. Board: title "Check Q9", sub "Tap to fix now" 13 muted → App: student name as title, "Check Q9" under it. Fix: title `Check Q$label`, line `${name} · Tap to fix now` (the name stays; a stack needs it).
- B · **S2** · S · `scan_cards.dart:137-140`, `:143` · Which-class text. Board: "Which class is Cruz, Ben in?"; buttons "Malunggay", "Kamagong" → App: "Which class is ID 2026 in?"; buttons with full class names. Fix: use the name when every listed student has the same one, else keep the ID (see D); use `shortClassName` on the buttons.
- B · **S2** · S · `scan_cards.dart:155,159` · Add-class text. Board: "[She] is in Grade 8 Narra, which doesn't use Math Quiz 3"; button "Add Narra to quiz" → App: "Grade 8 Narra doesn't use Math Quiz 3."; button with full name. Fix: `shortClassName` on the button; "They are in [class], which doesn't use [quiz]."
- B · **S2** · S · `scan_screen.dart:179,190` · Any-quiz counter. Board: 15/800, sub 13 #E3E5E1 → App: 13/700, sub 12 white70. Fix: those values.
- B · **S2** · S · `scan_cards.dart:320`, `:89,101,119` · X on problem cards. Board: none on No ID, Unknown ID, Already scanned → App: X present, doing the same as Leave unmatched or Keep first. Fix: remove `close` on those three cards.
- B · **S3** · S · `scan_screen.dart:217` · Moved pill type. Board: 14/800, height 44 → App: 13/700, 48. Fix: 14/800, draw 44.
- B · **S3** · S · `scan_cards.dart:376-382` · Ask-card X. Board: icon 20, tucked into the corner with -11 margins → App: icon 24, in the flow, pushing the title. Fix: icon 20; `Transform.translate(11,-11)`.
- B · **S3** · S · `scan_cards.dart:146` · Ask button border. Board: #5A5F65 on ask cards, #C9CCD0 on problem cards → App: outline on both. Fix: `side: muted` on ask cards.
- B · **S3** · S · `widgets/camera_pane.dart:86-87` · Frame guide. Board: top 140, stops above the card, about 302×404 → App: top 72, runs behind the card (golden) and under the moved pill. Fix: `top: 140, bottom: 148` (the bar is outside this stack), keep A4 ratio.
- B · **S3** · S · `camera_pane.dart:157` · Bottom bar height. Board: 152 incl. padding 20 → App: about 120 plus inset. Fix: fixed height 152 including inset.
- B · **S3** · S · `camera_pane.dart:186-196` · Shutter. Board: solid 76, 5px dark gap, 4px white ring outside → App: 76 outer including the ring. Fix: outer 84.
- B · **S3** · S · `scan_screen.dart:269` · Sound icon. Board: one speaker icon → App: speaker and vibrate side by side in "both" mode (golden). Fix: speaker only for "both"; the other modes keep their own single icon.

## Results

Uses R2, R3, R6, R12, R14. Golden shows the older scores-on state.

- A · **S1** · M · `results_screen.dart:130` · Search. Board: pill field "Name or ID", height 40, #F2F3F0, search icon → App: none. Fix: add a local query; filter by `foldName` and ID.
- A · **S1** · S · `results_screen.dart:43,133-135` · "To check N" filter. Board: chip with flag icon → App: none. Fix: add `_View.toCheck`, listing `s.toCheck > 0`.
- A · **S2** · S · `results_screen.dart:113-116` · Class pill. Board: bordered, height 30, padding 0 12 0 10, 14/700 → App: bare dot and text, 15/700. Fix: wrap in that pill.
- A · **S2** · S · `results_screen.dart:120` · Scanned icon. Board: scan icon 16 before 32/40, 14 → App: no icon, 15. Fix: add icon; size 14.
- A · **S2** · S · `results_screen.dart:133-135` · Chip icons. Board: sort, flag, person at 14 → App: none. Fix: add them.
- B · **S1** · S · `results_screen.dart:327-330` · Row with something to check. Board: opens Scanned sheet → App: opens the student report. Fix: `s.toCheck > 0 || student == null` opens `StudentSheetScreen`.
- B · **S1** · S · `results_screen.dart:136-143` · Show scores placement. Board: beside the search field, height 34, 13/700, no icon → App: in the chip row, 40, 14/700, eye icon. Fix: move it into the search row.
- B · **S2** · S · `results_screen.dart:136` · Show scores state. Board: `aria-pressed` toggle → App: vanishes after tap, no way to re-hide. Fix: toggle "Show scores" / "Hide scores"; hide only when the global switch is on.
- B · **S2** · S · `results_screen.dart:133-135,184-188` · Chip wording and size. Board: "Last name", "To check 3", "Missing 8"; height 34, padding 11, 13/700 → App: "A–Z", "Score", "1 missing"; 40, padding 15, 14/700. Fix: rename and resize; keep the padded tap target.
- B · **S2** · S · `results_screen.dart:134` · Score sort chip. Board: none → App: shown when scores are revealed. Fix: remove `_View.byScore` and the chip.
- B · **S2** · S · `results_screen.dart:293-302` · Row leading icons. Board: none; name at the gutter → App: flag, tick or X, or an empty 20px gap that indents every name. Fix: remove `leading` (red score still signals below pass; check status is in the pill).
- B · **S2** · S · `widgets/charts.dart:84-93` · Pass line. Board: none, only the label → App: vertical grey line across the chart. Fix: remove it.
- B · **S2** · S · `charts.dart:100` · Band labels. Board: one line, "70s ▲ pass" 800 ink → App: count on a second line, all muted regular. Fix: remove the count; mark band `w800`, `p.ink`.
- B · **S2** · S · `results_screen.dart:95` · Export icon. Board: arrow up out of a tray → App: download arrow. Fix: `Icons.file_upload_outlined`, here and at `quiz_options_sheet.dart:70`.
- B · **S3** · S · `charts.dart:55`, `results_screen.dart:127` · Chart. Board: height 64, top 16 → App: 74, 18. Fix: those values.
- B · **S3** · S · `results_screen.dart:203,205,228,236,249` · Strip. Board: value 26/-0.52, small 15, margin 18, padding 11 → App: 28/-0.5, 16, margin 20, padding 12. Fix: those values.
- B · **S3** · S · `results_screen.dart:244` · Passed icon. Board: tick in a circle → App: bare tick. Fix: `Icons.check_circle_outline`.
- B · **S3** · S · `results_screen.dart:111` · Header gap. Board: 8 above class row → App: 4. Fix: 8.
- B · **S3** · S · `widgets/ruled.dart:52`, `results_screen.dart:304` · Row. Board: ID 12, padding 11 → App: ID 13, padding 12. Fix: add a `style` to the subtitle and pass the padding.

## Scanned sheet (ScannedSheet)

All `(code)`. Spec marks this for part 3, and it is effectively unbuilt.

- A · **S1** · M · `screens/student_sheet_screen.dart:53-65` · Photo card. Board: bordered card radius 14; 84×104 thumbnail rotated -2°; "Photo of the sheet" 15/700; "Scanned Nov 4, 9:47 AM" 12; pills View and Rescan → App: bare 200-high image. Fix: build the card. View opens `_PhotoScreen`; Rescan opens `ScanScreen(quizId, classListId)`, where the Already scanned card handles the replace.
- A · **S1** · S · `student_sheet_screen.dart:40-52` · Right, Wrong, To check strip. Board: 3 cells, value 24/800, wrong in red → App: large score and percent. Fix: replace with the strip, computed from `grade.questions`.
- A · **S1** · L · `student_sheet_screen.dart:83-98` · Fix on this screen. Board: yellow-edged note #FDFBEE, 4px left, radius 0 14 14 0; "Question 9: two bubbles filled (B and C)" 13/800; helper 14; A to D at 48 radius 12, the read ones with a 2px ink border; "Leave blank (no point)" → App: yellow "Fix" button opening `CheckScreen`. Fix: inline a note for each open flag, holding the choice in state.
- A · **S1** · M · `student_sheet_screen.dart:78-81,115-139` · All-answers grid. Board: heading; two columns (gap 18), row height 38; number 14/800 muted; 26 circle: solid ink for right, 2px red outline for wrong; "key B" 12 red; yellow "B+C" and "check" → App: one-column ruled list with `check_circle` icons. Fix: replace `_row` with that grid.
- A · **S1** · S · `student_sheet_screen.dart:83` · Footer. Board: "Saving updates [name]'s score and student summary" 12; filled "Save and re-score" 52 → App: none; saves on each fix. Fix: add it; write the held choices with `setResolved` on tap.
- A · **S2** · S · `student_sheet_screen.dart:36-38` · Eyebrow. Board: "SCANNED SHEET · MATH QUIZ 3" → App: none. Fix: add `Eyebrow`.
- A · **S2** · S · `student_sheet_screen.dart:38` · Class pill beside the ID. Board: bordered pill height 30, ID 14 → App: no class, ID 13. Fix: add the same pill as Results.
- A · **S2** · S · `student_sheet_screen.dart:36` · Person icon. Board: top right, opens the student's report → App: none. Fix: add an `IconButton` (hide it when unmatched).
- A · **S2** · S · `student_sheet_screen.dart:78` · Legend. Board: "All answers" left; "● right ○ wrong" right, 12 → App: none. Fix: part of the grid header.
- B · **S2** · S · `student_sheet_screen.dart:43,134` · "needs review" chip. Board: "To check" and "check" wording, title case → App: lowercase "needs review". Fix: remove with the rebuild.

## Edit quiz confirm (EditQuizConfirm)

- A · **S1** · M · `screens/edit_quiz_screen.dart:74-112` · Whole sheet, `(code)`. Board: "Save these changes?" 24/800; "[quiz] · N sheets already scanned" 14; a row per change with a 36 tile, title 16/700, note 13; "Keep editing"; "Save and re-score" → App: saves directly, or uses two plain dialogs. Fix: build the sheet from a diff of the form values, show it when `n > 0` and something changed; route the two existing dialogs through it (see C and D).

## Edit quiz (EditQuiz)

Uses R9, R10, R13, R16.

- A · **S1** · M · `quiz_form.dart:499`, `:500-503` · More options row. Board: collapsed row "More options / Nov 4, instructions, 2 sheets per page", holding Date, Instructions and Sheets per page → App: Date loose at top level, the other two missing. Fix: add the row with Date now; instructions and per-page wait for part 4 (see D).
- A · **S2** · S · `quiz_form.dart:637-677` · Collapsible Classes. Board: collapsed "Classes / names" → App: always open. Fix: add a collapse row, closed by default.
- B · **S1** · S · `quiz_form.dart:557-565,568` · Pass mark control. Board: no stepper, chip row plus "14 of 20 right to pass" 13 → App: large ± stepper and a 75% chip. Fix: delete the stepper and the 75 preset; add a Custom chip (flex 1.3) and its field (44 high, 2px ink border, value 20/800, "%" 18/800, "Any number from 1 to 100", range 1 to 100).
- B · **S1** · S · `quiz_form.dart:288-310`, `screens/edit_quiz_screen.dart:171-173` · Header. Board: X; centred "Edit quiz" 26/800 → App: X and note "Nothing changes until you save"; eyebrow; quiz name 30. Fix: add a `centredTitle` to `FormPage`; drop note and eyebrow.
- B · **S2** · S · `edit_quiz_screen.dart:197`, `quiz_form.dart:549-550` · Print warning. Board: print icon 14 and "Changing this means printing new sheets." 12, under Number and under Choices → App: longer sentence, 13, no icon, under Number only. Fix: use the board text under both when locked.
- B · **S2** · S · `quiz_form.dart:604-618` · ID digits. Board: one bordered row: title 15/700, sub 12, then − value 17/800 +; no label above → App: label above, large value left, both buttons right. Fix: rebuild as that row.
- B · **S2** · S · `edit_quiz_screen.dart:136-141`, `quiz_form.dart:497` · Key row. Board: title "Answer key", sub "20 of 20 set", "Edit key" 14/700, chevron 17; no label above → App: label above; title "20 of 20 answers set"; sub "Change letters or scan a new key sheet"; 15/700; chevron 20. Fix: board text; drop the label.
- B · **S2** · S · `quiz_form.dart:496-498` · Order. Board: Classes, then Answer key → App: Answer key, then Classes. Fix: swap.
- B · **S2** · S · `edit_quiz_screen.dart:214-222` · Delete. Board: red text link with trash 17, 44 high, 15/700, margin 14 → App: divider, "Danger zone", outlined red button. Fix: replace with the link.
- B · **S2** · S · `edit_quiz_screen.dart:186-192` · Note wording. Board: "32 sheets are already scanned. Changing the pass mark or the key re-scores them." → App: adds "and refreshes their report cards". Fix: board text.
- B · **S2** · S · `quiz_form.dart:487` · Mix row sub (edit). Board: "Off · all 20 are A to D" → App: the example text. Fix: pass the board line when editing.
- B · **S3** · S · `quiz_form.dart:219-220,215,224` · Box row. Board: title 15/700, sub 12, padding 11/14, chevron 17 → App: 16, 13, 12/14, 20. Fix: those values.
- B · **S3** · S · `quiz_form.dart:290` · X size. Board: 44 box at x=12, stroke 2.2 → App: 48 at x=6. Fix: inset 12.

## New quiz (NewQuiz, NewQuizOpen)

Uses R9, R10, R13. Pass mark and ID digits are the same shared controls listed under Edit quiz (fix once). NewQuizOpen's Custom field is specified there too.

- A · **S2** · M · `quiz_form.dart:637-677` · Classes card. Board: all in one bordered radius-12 box; header + "1 selected"; rows with check 22, dot, name 15/700, right "40 students" 12; "Show all 11 classes" and chevron → App: full-bleed ruled rows, count under the name. Fix: rebuild inside a `_Collapsible`, closed by default with the selected name.
- A · **S2** · S · `new_quiz_screen.dart:150-166` · Answer key card. Board: same collapsible, closed "Type it in now"; radios 20, title 15/700, sub 12 → App: full-bleed, 17/700, 13, always open. Fix: use `_Collapsible`.
- A · **S2** · M · `quiz_form.dart:499` · Instructions. Board: textarea, 160 limit, "Prints on every sheet", count → App: none. Fix: add once the sheet can print it (part 4, see D).
- A · **S2** · M · `quiz_form.dart:499` · Sheets per A4 page. Board: 1 / 2 / 4 segments with note → App: none. Fix: part 4, needs layouts and a paper test.
- A · **S2** · S · `quiz_form.dart:681-697` · Date inside More options. Board: 46 high, 16 → App: top level, 52, 17. Fix: move; those values.
- B · **S1** · S · `screens/new_quiz_screen.dart:112-113`, `quiz_form.dart:288-310` · Header. Board: centred "New quiz" 26/800 → App: "Takes about a minute" and left 30. Fix: same as Edit.
- B · **S2** · S · `quiz_form.dart:510,522-546` · Custom count. Board: collapsed pill shows the number ("35") → App: pill says "Custom", field stays below. Fix: label = count once the field loses focus; tapping reopens the field.
- B · **S2** · S · `quiz_form.dart:499-503` · Order. Board: Classes, Answer key, More options → App: Classes, Date, Answer key. Fix: reorder.
- B · **S3** · S · `quiz_form.dart:644` · Show all. Board: "Show all 11 classes", chevron down → App: "See all", chevron right. Fix: wording and icon.
- B · **S3** · S · `new_quiz_screen.dart:163` · Later sub. Board: "Print now, add the key before scanning" → App: "You can print sheets now and add the key before scanning". Fix: board text.
- B · **S3** · S · `quiz_form.dart:487` · Mix sub. Board: ends at "20 A to D" → App: adds ", in separate sections". Fix: trim.
- B · **S3** · S · `quiz_form.dart:649` · Label. Board: "Classes" → App: "Classes taking it". Fix: goes with the rebuild.

## Home (Main)

Uses R1, R2, R3, R4, R6, R8, R11, R12, R14.

- A · **S2** · S · `screens/quizzes_screen.dart:227` · "Scanning" pill on the card. Board: half-filled circle, above the name → App: none. Fix: add the status pill; name top margin 6.
- A · **S2** · S · `screens/home_shell.dart:62-70` · "Scan" label. Board: 44 circle, margin-top -4, label 11/800 under it → App: 56 circle, no label. Fix: same `Column` as the tabs: 44 circle, icon 28, label.
- A · **S2** · S · `quizzes_screen.dart:142-145` · "Not printed" pill together with "No key". Board: subtitle shows count and red No key; right side shows pill then chevron → App: only one of the two, inline. Fix: No key in the subtitle whenever unset; Not printed as a trailing pill.
- B · **S1** · S · `quizzes_screen.dart:211-217` · Card pill. Board: yellow, "3 to check", 13/800, height 28, padding 0 10 → App: dark, flag and "3". Fix: match it; the tap area stays 48.
- B · **S2** · S · `quizzes_screen.dart:124` · Marked row tap. Board: Results → App: Quiz. Fix: `q.classes.length == 1` goes to Results; several go to Quiz (see D).
- B · **S3** · S · `quizzes_screen.dart:122` · Marked chevron. Board: only on Coming up → App: both. Fix: `if (!marked)`.
- B · **S3** · S · `quizzes_screen.dart:183-185` · Card shape. Board: radius 18, padding 16 16 16 18, 12 down to status → App: 16, padding 8 16 16 18. Fix: those values; keep the 48 tap areas by negative margin or padded hit test.
- B · **S3** · S · `widgets/class_dot.dart:55-58` · Stacked dots. Board: overlap (ring 2, margin -2) → App: side by side with +2. Fix: `Align(widthFactor: .7)`.
- B · **S3** · S · `quizzes_screen.dart:156` · Date tile. Board: 40 → App: min 46. Fix: 40; let "Today" overflow its box.
- B · **S3** · S · `quizzes_screen.dart:47,53,62` · Header icons. Board: 24 → App: 26. Fix: remove `iconSize`.
- B · **S3** · S · `quizzes_screen.dart:246` · Bar track. Board: alpha .2 → App: .22. Fix: `.2`.

## Quiz

Uses R2, R3, R4, R5, R6, R7, R14, R16.

- A · **S2** · S · `screens/quiz_screen.dart:192-202` · "Scanning" pill at the end of the meta row. Board: outlined pill → App: none. Fix: show when `classToGoOn` exists and sheets exist.
- B · **S1** · S · `quiz_screen.dart:277` · Not-started row tap. Board: not a link, pill and blank 17 → App: tap opens the scanner. Fix: `onTap: has ? … : null`, and a trailing 17 spacer after the R2 pill so rows align.
- B · **S1** · M · `quiz_screen.dart:390-425` · Strip. Board: full box, 1px #C9CCD0, radius 14; icon 20 and chevron 14 on the first line; value 22/800, margin 8; label 12 below; padding 12 12 12 14; "32" with small "/40" 14 muted → App: rules top and bottom only, label first, icon beside value, chevron after value, one size. Fix: rebuild `cell`.
- B · **S2** · S · `quiz_screen.dart:249` · Class bar fill. Board: the class's colour → App: ink. Fix: `classColor(c.list)`.
- B · **S2** · S · `quiz_screen.dart:237-241` · Class row layout. Board: 12 dot in its own column centred across both lines, gap 12; bar aligned under the name → App: 10 dot on the name line; bar starts under the dot. Fix: pass dot as `leading`.
- B · **S2** · S · `quiz_screen.dart:284-294` · Hardest card. Board: outlined, 36 tile radius 10, title 16/700, chevron 17, margin top 16 → App: soft fill, bare 22, 17/700, margin 18. Fix: those values.
- B · **S2** · S · `quiz_screen.dart:335-350` · Class selector. Board: bordered box, 64 high, radius 16, padding 0 14; dot 14; name 16/800; chevron 18 → App: no border, 56, dot 12, 17/700, chevron 20. Fix: those values.
- B · **S2** · S · `quiz_screen.dart:354-358` · Scan button. Board: 64, icon 30 → App: 56, icon 26. Fix: those values.
- B · **S3** · S · `quiz_screen.dart:198-199` · Meta row. Board: icon 16, text 14 → App: 15, 15. Fix: those values.
- B · **S3** · S · `quiz_screen.dart:254` · Row count. Board: 12 regular → App: 13/700. Fix: that style.
- B · **S3** · S · `quiz_screen.dart:315` · Footer padding. Board: 12 20 26 → App: 12 18 16. Fix: bottom 26 when no system inset.

## Moved sheets (MovedSheets)

All `(code)`. Uses R6, R7.

- A · **S2** · S · `screens/moved_sheets_screen.dart:64` · Class dot. Board: 10 dot, 13 → App: no dot, 12. Fix: add it.
- B · **S1** · M · `moved_sheets_screen.dart:42-48,53` · Grouping. Board: headed sections "Another quiz" and "Another class, same quiz" 14/700, ruled full-bleed rows → App: soft cards with a small label inside each. Fix: group rows by `movedFrom`; `Padding(13,20)` with a top rule.
- B · **S2** · S · `moved_sheets_screen.dart:65-83` · Buttons. Board: equal width (`flex:1`), 44; View outline #5A5F65; Remove outlined red → App: content width; Remove is a bare text button. Fix: `Row` of two `Expanded`; `DangerButton`.
- B · **S2** · S · `moved_sheets_screen.dart:37-38` · Intro. Board: 15, under the title, in the body → App: 13 in the `AppBar`. Fix: put it in the body; pass no `subtitle`.
- B · **S3** · S · `moved_sheets_screen.dart:58,62` · Row type. Board: name 17/700, saved 14 → App: 17/800, 15. Fix: those values.
- B · **S3** · S · `moved_sheets_screen.dart:89-92` · Footnote. Board: pinned at the bottom, 13, padding 14 20 30 → App: last list item, 12. Fix: use `TitledPage.bottom`.

## Quiz options (QuizMenu)

Uses R6. The export icon is fixed under Results.

- A · **S2** · S · `widgets/quiz_options_sheet.dart:36` · Icon tiles. Board: 40 tile, radius 12, #F2F3F0 (delete #FBECEA), icon 20, gap 14 → App: bare 22, gap 10. Fix: add a tile, add a `dangerSoft` token; dark mode needs its own value.
- B · **S2** · M · `screens/quiz_screen.dart:54-64` · Duplicate. Board: opens New quiz → App: makes a "(copy)" and opens Edit. Fix: open `NewQuizScreen` prefilled from the spec and key; nothing exists until saved, so the delete-on-leave logic can go.
- B · **S2** · M · `quiz_screen.dart:162`, `quiz_options_sheet.dart:66` · Print. Board: opens an answer sheet page → App: system print dialog at once. Fix: part 4; for now add a `SheetPreview` page with a Print button.
- B · **S3** · S · `quiz_options_sheet.dart:65,70` · Chevrons. Board: none → App: on Edit and Export. Fix: remove `trailing`.
- B · **S3** · S · `widgets/icon_count.dart:25-26`, `quiz_options_sheet.dart:55-56` · Header meta. Board: icon 16, 14, gap 12 → App: 14, 13, gap 14. Fix: pass sizes.
- B · **S3** · S · `quiz_options_sheet.dart:49` · Header rule. Board: divider under the header, padding 0 12 12 20 → App: `RuledList`'s rule, padding 0 6 14 18. Fix: those values.

## Delete quiz (DeleteQuiz)

Closest match of all boards. Uses R6, R9.

- B · **S2** · S · `widgets/delete_quiz_sheet.dart:79` · Classes affected. Board: short names → App: full names, wrapping (golden). Fix: `shortClassName`.
- B · **S3** · S · `delete_quiz_sheet.dart:100` · Keep button. Board: 17/700 → App: 16. Fix: `textStyle` 17.
- B · **S3** · S · `delete_quiz_sheet.dart:74` · Body. Board: line height 1.5 → App: 1.3. Fix: `.copyWith(height: 1.5)`; also 1.45 on the note and the export line.

## Answer key (AnswerKey)

All `(code)`. Uses R7. This screen already uses the 20 gutter.

- B · **S2** · S · `screens/key_screen.dart:201-202` · Count line. Board: "All 20 questions", always → App: "Scroll for Q11–Q20", over 10 only. Fix: `'All ${questions.length} questions'`.
- B · **S3** · S · `key_screen.dart:210` · Hard items. Board: 44 high → App: 48 (theme minimum). Fix: draw 44, padded.
- B · **S3** · S · `key_screen.dart:234` · Footer. Board: 12 20 26 → App: 12 20 16. Fix: bottom 26 when no inset.

## Quiz sections (QuizSections)

Golden matches closely. Uses R7, R13.

- B · **S3** · S · `widgets/quiz_form.dart:741` · Type pill text. Board: 14/700 → App: 15/700, cramped on "True / False" (golden). Fix: add a `size` to `PillChoice`; 14 here.
- B · **S3** · S · `screens/sections_editor_screen.dart:92,156` · Spacing. Board: card top 18 under the text → App: 12. Fix: first card 18.

---

## C. KEEP: the app is right, and the board should be updated

Spec line: "warnings about data, empty states and tips the app has and the boards lack stay in the app".

**Home**
- Search field and "No quiz matches."; "No quizzes yet. Make one to print." (empty states).
- Tappable quiz name on the card (the board has no other way to reach this quiz; see D).
- "Today" in the date tile.
- Snackbar "Make a quiz first, then scan its sheets." (spec part 2).
- Dark theme (no board; keep it, see D).

**Quiz**
- "Answer key" button in place of the scan row when no key is set.
- "Print one copy…" only before printing and with no sheets (the board shows it always, even at 32/40).
- Sheet preview before scanning.
- "Scan which class?" sheet (the board has only the control).
- Chevron on the class selector only with several classes.
- To-check cell only tappable when there is something to check.
- Hardest card hidden with no scores; "No question was missed".
- Options hidden when they can't apply (Edit and Duplicate for old quizzes, Export with no sheets).

**Scanner**
- Hint "Hold the phone over the sheet" and the camera error line.
- Class picker slabs (spec: "the class picker stays").
- To-check pill hidden while a card waits (spec).
- Thin wording changes that are more correct than the board: "a corner of the sheet is hidden" (spec: no technical terms; the board says "corner marker"); "empty or unclear" (rule 1 covers unclear); "Their sheet" (the app does not know gender).
- "Saved in [class]" and "quiz · class" lines on problem cards (spec: must name the class, and no selection from Home).
- Cards with no board but spec backing: Sheet not matched, Which class took this quiz?, Add a class first, Trouble.
- The name dialog for Add to class, and the Pick student sheet (spec part 1).
- "N to check" under the answers on saved cards.
- Sheet not matched in place of a name on moved cards (spec table).
- Remove scan confirmation (spec).
- ", no score yet" on moved cards for a quiz with no key (spec).

**Results**
- Check cell opening Check; its chevron (no board state, useful shortcut, leave it until ScannedSheet is built, then review).
- Strip and chart hidden with no sheets; thin base mark on empty bands.
- Export disabled with no sheets.
- "Show scores" hidden when the global switch is on.
- Footer "Exports show names and IDs. Staff only." (the board also has it).

**Scanned sheet**
- Handwritten name crop.
- "This sheet is gone." state.
- `CheckScreen` for "Who is this?" matching and "Remove this sheet" (no board; still needed for unmatched sheets).

**Answer key**
- First-time screen; "N to fix"; "? tap to fix" and "Keep X"; Save disabled until complete.
- Hard items hidden until there are scores (the analysis would be empty).
- "for these classes" wording when several classes.
- Key camera's own refusal messages.

**Edit quiz**
- Footer "Saving re-scores N sheets…".
- "Change the questions?" and "Print new sheets?" safety steps (they must survive inside the new sheet, see D).
- Disabled presets when questions don't fit, and error lines.
- "Edit sections" row for multi-section quizzes.
- Locked class checkbox with "N sheets scanned".
- Inline "Add another class" route and "Add a class" empty state.

**New quiz**
- Footer "20 questions · 1 class · … · prints 1 sheet on A4".
- Hint under the custom count.
- Buttons disabled until valid.
- Create and print going on to the key (the radio would otherwise do nothing).
- ID digits default of 6 (the board's 8 is sample data, and import warns when IDs are longer).

**Sections**
- Typing the count as well as ±; looks the same as the board.
- Remove hidden for the only section.
- "(kept as it is)" for old types; A to C retained on a section that already has it.

**Delete quiz**
- With no sheets, Export hidden and "Delete quiz" wording.
- Export asking which class when several (Results is per class).

**Stale items in the older differences list, now false**
- "Letter pill gap 2 vs 6": the 48 tap box around a 44 pill plus spacing 2 draws exactly 6.
- Settings tab, Marked rows with averages, raw engine messages, and Already scanned dialog in the scanner: all fixed (the dialog remains only inside `CheckScreen`).

---

## D. BOARD PROBLEMS, with my recommendation

1. **Instructions and Sheets per page have no data or layout yet.** The printed sheet can't show instructions or two or four per page (spec part 4, "no change to the printed sheet" for this branch). Recommend building the More options row with Date now, and not showing inactive fields; add them in part 4 with the paper test. Summary line until then: the date alone.
2. **Saving a choices change on a printed quiz (EditQuizConfirm).** The board saves "A to D → A to E" under the same quiz, with "the 32 scanned sheets need scanning again". The markers carry the quiz ID, so sheets already out would then be read against the wrong layout, which the spec's anti-goals forbid, and `AppDb.isLocked` blocks it. Recommend keeping the app's copy: same row and red warning, but the note says "Printed sheets won't match. This saves as a new copy." and the button says "Save as a new copy". Change the board.
3. **Home card has no way to the Quiz.** The board's card links only to Results and Scan, and the quiz isn't listed anywhere else on Home. Keep the tappable name.
4. **Marked row → Results with several classes.** Results is one class; the board's "2 classes" row can't pick. Single class goes to Results; several go to Quiz.
5. **Any-quiz "1 to check" → Results.** That pill covers sheets from several quizzes, and Results is one quiz and class. Open the newest flagged sheet's Results; count only this visit's sheets, like "6 sheets saved so far".
6. **"Which class is Cruz, Ben in?"** Rule 2 says the same ID with a different name is two children, so one name can't be assumed. Use the name only when all listed names match, else the ID.
7. **"She is in…", "Her sheet".** The app has no gender. Use "They are in…", "Their sheet", and update the board.
8. **Sample IDs with a dash (2026-0104).** IDs are digits only. Treat as sample data; update the board to digits.
9. **Quiz strip 32/40 next to class rows 32/40 and 0/38.** The whole-quiz figure should be 32/78; the app's sum is right.
10. **Kamagong has two colours.** #3A7BD5 on Main, Quiz and NewQuizOpen rows; #6E5BD0 on the moved boards and Coming up. Sample data; pick one on the board. App is unaffected.
11. **ScanMovedQuiz counter** shows the quiz name with no dot and no sound button, while Scan and ScanMovedClass show the class and dot, and only Scan has sound. A counter of the class is what 32 / 40 counts. Keep class and dot everywhere and the sound button whenever a quiz is selected.
12. **ScanAny has no sound button.** The app follows the board, but then a teacher can't mute from Home. Recommend adding it to the board and the app (S3, S), since Settings is otherwise the only route.
13. **Fixed headers (Main, Results).** The boards scroll only the lower list, which leaves few rows on a small phone or with large text. Keep whole-page scrolling; not treated as a defect.
14. **"Last name" chip.** Names are one free-form field. A list of "Ana Reyes" sorted by the whole name is not by last name, and `_nameOrder` at `data/quiz_data.dart:146` does that. Recommend: sort on the part before a comma, else the last word, for this chip; keep showing the name as stored.
15. **Scanning needs a key?** The spec says scanning with no key is allowed ("no score yet"), but the Quiz footer's comment says it needs one and hides the scan row, while the spec's kept list keeps that button. Recommend keeping "Answer key" as the main button and adding a small icon-only scan button beside it, so both statements hold; the owner should confirm.
16. **No key card: button or timer?** ScanAsks shows "Scan next sheet"; the spec's saved cards pass by themselves at 3 s. The app does both, which is fine.
17. **ScanAsks and ScanProblems headers** ("When the app can't be sure", "Scanner · when a sheet can't be saved") are annotations for reviewers, not UI. Nothing to build; label them on the canvas.
18. **No dark boards.** The app has a dark theme. Keep it, and after R1 the Home card follows `p.soft` in dark as well.
19. **QuizSections back and Cancel go to New quiz only.** The screen also opens from Edit quiz; the app returns to its opener, which is right.

---

## Not checked

Sound and vibration patterns, any running phone, real rendering at 390 wide, and states with no golden. `▲` is not in the bundled font: it shows as an empty box in the golden, and on the phone it depends on the system fallback font, so check it there.
