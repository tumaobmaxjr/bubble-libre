# BubbleLibre UI audit: Classes, Settings, Import, Backup, navigation, theme

Target: canvas version 1793971656-a6aa. App: branch `tumaobmaxjr/scan-anywhere` at 0e1cb48. Paths are under `app/lib/`.

**How this was checked.** I read every board's HTML, the matching code, the two specs and the goldens. Nothing ran on a phone, because there is no Flutter on this machine.
- Goldens exist only for Classes, class screen, New class (light and dark), Delete class, Settings (light and dark) and Student report. They are 360 wide and the boards are 390.
- These screens have no image, so their findings are **from code only**: the bottom bar, Edit class, Item analysis, Import guide, Import check, Backup sheet, Add student and Edit student.
- Goldens render pushed screens as the root route, so no golden shows a back button.
- Item format: `[id][severity][effort]`, the difference with board and app values (file:line), then the fix.

## 1. Shared root causes (fix these first)

Each one clears many per-screen differences. Per-screen lists cite `R#` instead of repeating them.

Light colours are **already right**: paper, ink, muted, hairline, outline, soft, red, yellow and note all match the boards exactly. The font family matches too, and so do button shapes, sheet radius 22, input radius 12 and box radius 14. The problem is not the palette. It is component defaults, spacing and missing shared widgets.

| Token | Boards | App | Verdict |
|---|---|---|---|
| Page gutter | 20 (168 uses) | 18 (73 sites), 20 (11 sites, newest screens only) | R1 |
| H1 | 30/800, -0.02em (-0.6), lh 1.15 | 30/800; -0.3 on 7 screens, -0.6 only in FormPage | R9 |
| Sheet H2 | 23/800, -0.01em | 23/800, no tracking | R9 |
| Eyebrow | 13/700, 0.06em | 13/700, 0.78 | Match |
| Row title / sub | 17/700 and 13, or 15/700 and 12 in dense lists | always 17/700 and 13 | Per screen |
| Primary button | 56, stadium, 17/700 alone, 16/700 when paired | 56, stadium, 16/700 | R16 |
| Outlined button | 48 or 52, stadium | 48 | Per screen |
| Text input | Boxed, r12, 48-52, label above | Underlined Material default | R3 |
| Search | Soft pill, 40 or 46 | Two styles, 4 copies | R4 |
| Status pill | 26 high, r999, flag 14, 12/800, words | r6, 4/8 padding, no shared flag | R5 |
| Switch | 48x28, no ring | Material 3, 52x32, ring when off | R7 |
| Icons | One rounded 2px stroke set | Material Outlined | R8 |
| Back | Chevron | Arrow | R2 |
| Sheet handle | 40x4, 12 above, 14 below | 40x4 inside a 48 tall area | R15 |
| Dark mode | **No board at all** | Invented palette | D19 |

- [R1][S2][S] Gutter is 18, board is 20 (`widgets/page.dart:58,81`, `widgets/ruled.dart:41`, 73 `EdgeInsets` sites). Add `const gutter = 20.0` in `theme.dart`, use it in `RuledRow`, `Eyebrow`, `EmptyNote`, `TitledPage`, `FormPage`, then sweep the literals.
- [R2][S2][S] Back button is Material's arrow, board is a 24px chevron (`M15 5l-7 7 7 7`); theme has no `actionIconTheme` (`theme.dart:108`). Set `actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (_) => const Icon(Icons.chevron_left, size: 28))`. Code only.
- [R3][S1][S] No `InputDecorationTheme`, so every plain `TextField` is an underlined field with a floating label: Backup sheet (`widgets/backup_sheet.dart:37-41`), Edit student (`widgets/edit_student_sheet.dart:59-68`), Add student (`screens/class_list_screen.dart:395-406`), `askText` (`widgets/page.dart:171-176`). Add a theme with `OutlineInputBorder` r12, contentPadding 14/14, and put a `FieldLabel` above each field in place of `labelText`.
- [R4][S2][S] Four copied search fields in two styles (`class_lists_screen.dart:74-87`, `quizzes_screen.dart:74-87`, `class_list_screen.dart:193-204`, `new_class_screen.dart:131-143`). Add `SearchField({hint, height})`: soft fill, r999, icon 17-18, 15-16 text. Use 46/"Search" on Classes, 40/"Name or ID" on the class screen and Edit class, and keep the full phrase as the semantic label.
- [R5][S2][S] No shared status pill. `Highlight` is r6 with 4/8 padding (`widgets/highlight.dart:15-17`). Board has a 26 high, r999, 9 padding pill, flag 14, 12/800, "3 to check", plus a table tile of 30x26 r7. Add `ToCheckPill(n)`, `ToCheckTile()`, `DonePill()`, `ProgressPill(a,b)` and use them on the dashboard, Home and Quiz.
- [R6][S2][S] `SwipeActions` panes are 88 wide with text at 15/700 (`widgets/swipe_actions.dart:22,61-71`). Board: 76 wide, icon 20 above label 12/700, gap 4. Add an `IconData` to the action record.
- [R7][S2][S] Switch is default Material 3 with no `switchTheme` (`settings_screen.dart:236,242,252`; golden shows a dark ring and a dark thumb). Board: 48x28, off track #C9CCD0, no ring, 22 paper thumb. A small `PaperSwitch` is needed, because Material's track size can't be themed to this.
- [R8][S2][M] Icons are Material Outlined everywhere (`Icons.*`, 22 files); boards draw one consistent rounded set. Step 1 (S): swap the wrong glyphs: quiz count `format_list_bulleted` to `description_outlined`, export `file_download_outlined` to `ios_share` or an up arrow, remove `person_remove_outlined` to `close`, tab `groups_outlined` to `people_outline`, system theme `smartphone` to `contrast`. Step 2 (M): build an icon font from the board SVGs at dev time, with no runtime dependency, and swap the `IconData` constants.
- [R9][S3][S] Title tracking is -0.3, board -0.6 (`page.dart:36`, `class_list_screen.dart:179`, `item_analysis_screen.dart:70`, `student_report_screen.dart:65`, `results_screen.dart:108`, also `quiz_screen.dart:191`, `key_screen.dart:182`). Import titles have none (`import_guide_screen.dart:76`, `import_check_screen.dart:135`), and sheet H2s have none. Add `pageTitle()` and `sheetTitle()` helpers in `theme.dart`.
- [R10][S3][S] `IconButton` outside an AppBar is grey, board is ink (X on New class in the golden, `quiz_form.dart:290`, per-student Edit at `new_class_screen.dart:150`). Add `iconButtonTheme` with foreground `p.ink`.
- [R11][S3][S] `sheetText` forces line height 1.3 (`theme.dart:100`). Board: 1.15 on titles, 1.4-1.5 on body and notes. Add `.copyWith(height:)` on sheet body text, notes and multi-line hints.
- [R12][S3][S] Tabular figures are on for all text (`theme.dart:98`); no board uses them, and they make "Grade 8" and scores look wide. Make them opt-in, for score columns and IDs only.
- [R13][S3][S] Near-miss colours: `onNeedsYou` #1A1A1A against #1B1E21 (`theme.dart:29,42`), `cameraBlack` #0D0F10 against #0E1012 (`theme.dart:86`). Set them to the board values.
- [R14][S2][S] `TitledPage` puts back arrow and title on one line (`page.dart:27-40`). Board: a 48 row with the back chevron, then the title on its own line at the gutter. Affects Settings, and Moved sheets, Check and Scanned sheet outside my boards. When the route can pop, use a plain 48 AppBar and put the title below it.
- [R15][S3][S] `showDragHandle` reserves a 48 tall area (`theme.dart:149`). Board is 12 + 4 + 14 = 30. Turn it off and draw the handle in `showPaperSheet` and `showBackupSheet`.
- [R16][S3][S] `FilledButton` is 16/700 everywhere (`theme.dart:105`). Lone primaries on boards are 17/700 (Keep this class, Save file) or 17/800 (Choose Excel file, Add N students). Override at those call sites.
- [R17][S3][S] Footer bottom padding is 16 (`quiz_form.dart:317`, `page.dart:48`), board is 26. Delete sheet bottom padding is also 16 (`delete_class_sheet.dart:90`). Set both to 26.

## 2. Class dashboard: what each part needs, and whether the app has it

**Short answer: everything needs only existing data, and no database change. The only gaps are three missing definitions (D3, D5, D6) and one new parameter.** Build it as a rewrite of `screens/class_list_screen.dart`, with new widgets in `widgets/charts.dart`.

| Dashboard part | Data needed | Has it? |
|---|---|---|
| Header: dot, name, N students, N quizzes | `getClassList`, `classHex`, active students, `quizzesOfClass` | Yes, already loaded (`class_list_screen.dart:139`) |
| Card: newest quiz | Newest quiz with a sheet | Yes, `StudentReport.latest`, but it's null when the class has no students. Move it to a small `latestQuizOfClass` |
| Card: 32/40 pill | Matched active sheets, active student count | Yes, `SheetView.onList` + `studentsIn`, as in `results_screen.dart:90` |
| Card: 3 to check | Sheets with `toCheck > 0` | Yes |
| Card: bar and legend | `classStats(...).passed`, `.counted`; below = counted - passed; not scanned = total - onList; plus the to-check count (D5) | Yes |
| Passed, by quiz | `classStats` per quiz | Yes, one `sheetViews` call per quiz |
| Q1, Q2, Q3 labels | Position in the class's quizzes, oldest first | Yes, `_reports` sorts this way; rule for more than 3 is D4 |
| Tabs | Screen state | Yes, UI only. `PillChoice` fits with a height option |
| Students: per-quiz cells | `StudentReport.rows`: result, right, total, percent, one per quiz | **Yes, already computed** |
| Show / Hide scores | Per-visit flag + `showScoresProvider` | Yes, copy `_reveal` from `results_screen.dart:58` |
| Chip: Last name | Surname sort | **No field.** Single `name` column; derive it (D3) |
| Chips: To check N, Missing N | Count rows with `toCheck` or `missed` | Yes, derived; "Missing" meaning is D6 |
| Quizzes tab: date | `quizDay` | Yes |
| Quizzes tab: "32 of 40 scanned" | Same as the pill | Yes |
| Quizzes tab: "38 scanned, 2 absent" and Done pill | Whether a quiz is finished | **No stored state.** Derive it (D5b) |
| Quizzes tab: class average | `classStats(...).mps` | Yes |
| Quizzes tab: + New quiz | Start with this class ticked | **No parameter** on `NewQuizScreen` (`new_quiz_screen.dart:18`). Add `initialClassId` |
| Hard tab: hardest, answer, right/total | `itemAnalysis` + `hardestFirst` + `finding` for each quiz and class | Yes (`data/stats.dart`) |
| Hard tab: "3 questions below 75%" | Count `percent < 75` | Yes |
| Hard tab: open a quiz | `ItemAnalysisScreen(quizId, classListId)` | Yes |

## 3. A. MISSING: on the board, not in the app

### Class dashboard (`screens/class_list_screen.dart`)
- [A1][S1][S] Tabs Students / Quizzes / Hard questions: container soft r999, padding 4, gap 4; tab 38 high, 14/700, selected ink. Fix: `PillChoice` with height 38 and 14 text, placed between the card and the content.
- [A2][S1][M] Summary card: 1px outline, r16, padding 12/14, margin 12/20: quiz name 15/800, progress pill, spacer, to-check pill; tapping opens the quiz. Fix: `ClassSummaryCard`, hidden when the class has no quiz.
- [A3][S1][S] Stacked bar in the card: 12 high, r6, gap 2, ink/red/hairline, with legend 12 (swatch 9, r2; bold 24 passed, bold red 8 below, 8 not scanned). Fix: `StackedBar(height)`, also used at 8 high by the Quizzes tab; add the to-check segment from D5.
- [A4][S1][S] "Passed, by quiz" strip below a hairline: label 12/700 in two lines, then one mini bar for each quiz (8x22, r2) with Q1 at 12 and 31/40 at 13/800. Fix: add to the card, plain `Row`, one entry per quiz.
- [A5][S1][M] Per-quiz columns: header 30 high, 12/700; columns 50 wide centred; row 50 high. Hidden: 18px check, "Missed" 13/700 muted, yellow tile. Shown: score 16/800, red below pass. Fix: replace the Average column (`class_list_screen.dart:206-222,279-296`), filling cells from `r.rows`.
- [A6][S1][S] Show scores / Hide scores button: 34 high, r999, 13/700; off outlined, on ink. Fix: place right of the search, per-visit like Results.
- [A7][S1][S] Chips: Last name (active, sort icon), To check 3, Missing 10: 34 high, 13/700, padding 11, icon 14, gap 8. Fix: `FilterPill` shared with Results (`results_screen.dart:183`).
- [A8][S1][M] Quizzes tab, no such screen: "Newest first · class results only" 12/700 and + New quiz 14/700, then rows: name 16/800, "Nov 4 · 32 of 40 scanned" 12, pill, chevron 15; bar 8 high; "24 of 32 passed" and "Class average 74%" at 13. Fix: new `_QuizzesTab`; links per D8.
- [A9][S1][M] Hard questions tab, no such screen: "Pick a quiz to see its hard questions" 12/700, then rows: name 16/800, "Nov 4 · 32 sheets so far" 12, Q-chip (min 34x24, r6, ink, 13/800), "Hardest · answer C · 9/32 right" 13 with red bold score, "3 questions below the 75% target" 12, chevron 17. Opens `ItemAnalysisScreen`. Fix: new `_HardTab`.
- [A10][S1][M] Bottom bar on all dashboard boards, Classes active. App: "Pushed screens cover the bar" (`home_shell.dart:12`). Fix: extract `AppBottomBar`, move `_tab` to a Riverpod provider, and give the dashboard a `bottomNavigationBar`. A tab tap pops to the first route and sets the tab. This is much less code than nested navigators.
- [A11][S2][S] Legend footer, pinned above the bar: 12 muted. Hidden: check scanned, tile to check, "Missed: no sheet". Shown: "Red: below pass" in place of the check. Fix: add, and let it scroll on small phones (D7).
- [A12][S2][S] "+ New quiz" link on the Quizzes tab. Fix: opens `NewQuizScreen(initialClassId:)`.
- [A13][S3][S] Quizzes tab footnote: lock icon 14, "Class totals only. Open a quiz to see each student." 12 muted. Fix: last item in the tab.

### Settings (`screens/settings_screen.dart`)
- [A14][S1][S] Bottom bar on Settings, Quizzes and Classes both inactive. Fix: same as A10, `SettingsScreen` gets `AppBottomBar`. Tapping Quizzes pops to Home.
- [A15][S2][S] Icon tile on every row: 36x36, r10, soft, 20 icon, gap 14. App: bare 24 icon, gap 10 (`ruled.dart:43,45`). Fix: `RuledRow(iconTile:)`.
- [A17][S3][S] Shield icon 16 on "Exports show names and IDs. Staff only." (`settings_screen.dart:288`). Fix: wrap in a `Row`, as `item_analysis_screen.dart:91`.

### Bottom bar (`screens/home_shell.dart`)
- [A18][S2][S] "Scan" label under the button: 11/800, gap 3. App has none (`home_shell.dart:62-69`). Fix: same `Column` as the tabs.

### Item analysis (`screens/item_analysis_screen.dart`)
- [A19][S2][S] 75% target tick on every bar: 2x16, muted, 1px paper halo, at 75%. App has none (`:187-195`). Fix: `Stack` with `FractionalTranslation`, or a small painter; share with the bar in A3.
- [A20][S2][S] Header legend "| 75% target" after "Hardest first" (`:120`). Fix: add the 2x12 mark and words.
- [A21][S2][S] Yellow flag icon 14 on "Reteach first" (`:226`). Fix: `Row(flag, text)`.
- [A22][S3][S] "most chosen wrong" as header wording, app says "top wrong" (`:124`). Fix: change the text and drop the people icon.

### Classes (`screens/class_lists_screen.dart`)
- [A23][S3][S] Icon 16 before "11 classes" (`:60`). Fix: doc icon, as on the second item.

### New class and Edit class (`screens/new_class_screen.dart`)
- [A24][S3][S] Palette icon 16 before "Colour", gap 6, margin 12 below (`:335`). Fix: `FieldLabel(icon:)`.
- [A25][S3][S] Trash icon 18 on "Delete this class" (`:177`). Fix: give `DangerButton` an optional icon.
- [A26][S3][S] "· by last name" in the Students label (`:130`). Fix: add once D3 is built.

### Student report (`screens/student_report_screen.dart`)
- [A27][S3][S] Group label above the rows, 14/700 muted, padding 22/20/6 (`:72` has only a spacer). Fix: label "Quizzes", per D1.

### Backup sheet (`widgets/backup_sheet.dart`)
- [A28][S3][S] Placeholders "[School name]", "[Teacher name]" (`:37-41`). Fix: `hintText`, with the input change in R3.

## 4. B. NOT FOLLOWED: built differently

### Class dashboard, the current screen (`screens/class_list_screen.dart`)
- [B1][S2][S] "CLASS" eyebrow with dot above the name (`:168-176`). Board: no eyebrow, dot 12 in line with the name, gap 10. Fix: delete it and use a `Row`.
- [B2][S2][S] Name 30/800 (`:179`). Board: 26/800, -0.02em, lh 1.15. Fix: set it.
- [B3][S2][S] Student count is a bare number, 13, icon 14 (`:184-185`). Board: "40 students", "3 quizzes", 14, icon 16, gap 5, indent 22. Fix: plain `Row` of icon and text.
- [B4][S2][S] Student rows 17/700 and ID 13, height from content (`:277-278`). Board: 50 high, 15/700 ellipsis, ID 12. Fix: local row widget, not `RuledRow`.
- [B5][S2][S] Search is outlined r12, 48 high, hint "Find a student by name or ID" (`:193-204`). Board: soft pill, 40, "Name or ID". Fix: R4.
- [B6][S2][S] Extra chart icon in the app bar (`:149-155`). Board: Edit only. Card tap replaces it. Fix: remove with A2.
- [B7][S2][S] Sorted by whole name (`data/db.dart:495-498`). Board: last name. Fix: D3.
- [B8][S2][S] Chevron trailing the row at 17, with pill and average inline (`:279-296`). Board: 15 in a 22 column. Fix: with A5.

### Bottom bar (`screens/home_shell.dart`)
- [B9][S2][S] Scan circle 56 (`:66`). Board: 44, lifted 4. Fix: `Size(44, 44)`, `margin-top` -4.
- [B10][S2][S] Scan glyph `document_scanner_outlined` in paper colour (`:66-67`). Board: 28 frame with centre line, yellow #FFE14D. Fix: custom path or font icon, `needsYou` in light; dark per D19.
- [B11][S3][S] Tab glyphs (`:24-25`). Board: page with lines, two people. Fix: R8.

### Edit class (`screens/new_class_screen.dart`, code only)
- [B12][S2][S] Rows double-inset: `RuledRow`'s 18 inside `Padding(18)` puts text at 36 and rules at 18 (`:128,146`). Board: rules at 20, text at 20, padding 9/0. Fix: use a local row with no horizontal padding.
- [B13][S2][S] Row text 17/700 and 13 (`:147-148`). Board: 15/700 and 12. Fix: set.
- [B14][S2][S] Remove is a red `person_remove_outlined` (`:157`). Board: muted X, 18. Fix: `Icons.close`, muted.
- [B15][S2][S] Edit and Remove are 48 with 24 icons (`:150-159`). Board: drawn 40 with 18 icons, gap 10. Fix: `iconSize: 18`, keep the 48 target per D13.
- [B16][S2][S] Search outlined (`:131-143`). Fix: R4.
- [B17][S3][S] Column `spacing: 12` everywhere (`:129`). Board: label to search 6+4, buttons 6 after the list, hint 8, then Delete 26 above. Fix: explicit gaps.
- [B18][S3][S] Add and Import buttons 52 high (`:293`). Board: 48 here, 52 on New class. Fix: height parameter.
- [B19][S3][S] Hint 13 (`:176`). Board: 12, lh 1.4. Fix: set.
- [B20][S3][S] Delete this class 52 high (`page.dart:151`). Board: 50 here. Fix: leave at 52, as it matches every other danger button; update the board. Otherwise, pass a height.

### Item analysis (`screens/item_analysis_screen.dart`, code only)
- [B21][S1][M] Row is two lines: a Wrap, then the bar beneath (`:157-196`). Board: one line: Q 40 wide 17/800, circle 26, bar flex, "chose B" 12, score 52 wide right-aligned 16/800, gap 12. Fix: `Row`, and keep the Wrap only for `largeText`.
- [B22][S1][S] Reteach layout (`:230-233`): Q 40/800 with "9/32 got it right" 17/700 beside it. Board: Q 48/800 on the left; on the right 28/800 "9/32" over "got it right" 12 #C9CCD0. Fix: `Row(spaceBetween)` with end alignment.
- [B23][S2][S] List rule: only questions at or below 75% (`:111`). Board: 3 below + 2 above + "15 more above 75%", so at least the 5 hardest. Fix: `listed = hardest.take(max(5, countBelow75))`.
- [B24][S2][S] Bars and scores go red below the quiz pass mark (`:150`). Board: bar tick and wording are the 75% target. Fix: `i.percent < 75` (D15).
- [B25][S2][S] Quiz name 15/400 sentence case (`:65`). Board: 13/700 uppercase, 0.06em. Fix: `Eyebrow`.
- [B26][S2][S] "RETEACH FIRST" grey `p.outline` (`:228`). Board: yellow #FFE14D. Fix: colour (dark per D19).
- [B27][S2][S] Answer chip outlined (`:253-254`). Board: filled paper at 14%, 32 high, padding 12. Fix: fill.
- [B28][S3][S] Card r16, padding 18/16, margin top 20 (`:222-224`). Board: r18, padding 18, margin 18. Fix: set.
- [B29][S3][S] Yellow chip 14/700 (`:259`). Board: 14/800. Chip height 26ish against 32. Fix: set.
- [B30][S3][S] Export icon is a download arrow (`:53`). Board: up arrow and tray. Fix: R8.
- [B31][S3][S] Circle 24 (`:170`). Board: 26. Fix: set.
- [B32][S3][S] Row score 17/800 (`:183`). Board: 16/800. Fix: set.
- [B33][S3][S] Header 14/700 (`:120,124,126`). Board: 13/700. Fix: set.
- [B34][S3][S] "N more above 75%" with muted plain check 16 (`:139`). Board: circled check 15, ink. Fix: `check_circle_outline`.
- [B35][S3][S] Reteach margins: 6 under the label, 10 before chips (`:229,234`). Board: 10 and 14. Fix: set.

### Student report (`screens/student_report_screen.dart`)
- [B36][S1][S] Row shows big percent, and "16 of 20 right" in the subtitle (`:154,169-171`). Board: big "16" 20/800 + "/20" 14 muted, under it "80% · Passed" 12/700, and a subtitle with the date only. Fix: rewrite the trailing column; red applies only to the number, not "/20".
- [B37][S2][S] Eyebrow "Report card" (`:62`). Board and FlowMap: "Student summary". Fix: change the string; PDF wording is outside my boards.
- [B38][S3][S] Row padding 12, no gap above subtitle (`ruled.dart:41`). Board: 13 and 2. Fix: add a padding parameter to `RuledRow` and a 2 gap above its subtitle.
- [B39][S3][S] Below-pass label 12/800 (`:176`). Board: 12/700. Fix: 800 only for Missed.
- [B40][S3][S] Number tracking -0.5 (`:119`). Board: -0.56. Fix: set.

### Settings (`screens/settings_screen.dart`)
- [B41][S1][S] Back up and Restore are outlined pill buttons (`:283-286`). Board: full-width ruled rows: tile, 17 text, chevron 17. Fix: `RuledList` of `RuledRow`.
- [B42][S2][S] "Stays on this phone" is a plain 15 row (`:269-279`). Board: soft box, r12, padding 10/12, 14 text, lock 18, margin 0/20/12. Fix: `Container`.
- [B43][S2][S] Privacy title 17/400 and subtitle 12 (`:203-204,250-251`). Board: 16/700 and 13. Golden wraps the subtitle to two lines. Fix: pass styles.
- [B44][S2][S] Title beside the back arrow (`page.dart:27-36`). Fix: R14.
- [B45][S3][S] Appearance eyebrow has top 0 (`:217`), others top 26 (`page.dart:58`). Board: all top 24. Fix: `fromLTRB(20,24,20,8)`.
- [B46][S3][S] `PillChoice` padding 2, gap 4 by margins, 44 inner, 15 text (`quiz_form.dart:718,733-741`). Board on this screen: padding 4, gap 4, 48 inner, 14/700, icon 18. Fix: height and font parameters.
- [B47][S3][S] System icon `smartphone` (`:226`). Board: half-filled circle. Fix: `Icons.contrast`.
- [B48][S3][S] Paper size icon `print_outlined` (`:259`). Board: page with lines. Fix: `description_outlined`.
- [B49][S3][S] Chevron 20 (`:263`). Board: 17. Fix: set.
- [B50][S3][S] Exports line 12 (`:288`). Board: 13, padding 14/20. Fix: set.
- [B51][S3][S] Brand: mark 32, name 15/700, gap 10, top 8 (`:290-297`). Board: mark 40, 17/800 -0.01em, gap 12, top 26. Fix: set; note that the mark redraws thinner above 32 by design.

### Backup sheet (`widgets/backup_sheet.dart`, code only)
- [B52][S1][S] Fields underlined, floating label (`:37-41`). Board: label above 14/700 muted, box 48, r12, #5A5F65, 16 text. Fix: R3.
- [B53][S2][S] Note is `NoteBox`, yellow-edged and square (`:54-55`). Board: soft fill, r14, padding 13/15, 15 text, lh 1.45, **bold** first sentence. Fix: plain `Container` with `Text.rich`.
- [B54][S2][S] Cancel is 48 high, Save 56 (`:58-64`, theme defaults), so the two don't match. Board: both 56, 17/700; Cancel border #5A5F65. Fix: `minimumSize: Size(48, 56)` and text style on both.
- [B55][S3][S] Sheet padding top 20 + handle area (`:47`). Board: 14 + handle + 6 above the title. Fix: R15.
- [B56][S3][S] Body line height 1.3 (`:50-51`). Board: 1.45. Fix: R11.

### Classes (`screens/class_lists_screen.dart`)
- [B57][S1][S] Swipe label "Rename" (`:105`). Board: "Edit", and the hint above says "Swipe left to edit". Fix: rename; also update the semantic string at `:93`.
- [B58][S2][S] Dot sits in the title line and counts start under the dot (`:109-112`, golden). Board: dot 12 centred on the whole row, gap 12, name and counts share a column. Fix: `RuledRow(leading: ClassDot(c, size: 12))` with `spacing: 12`.
- [B59][S2][S] Swipe panes text only, 88 wide (`:104-107`). Fix: R6 with pencil and trash.
- [B60][S2][S] Quiz count uses the bullet-list icon (`:118`). Board: page with lines. Fix: R8.
- [B61][S3][S] Header counts 13 with icon 14 (`:60-63`). Board: 14 with icon 16, gap 5. Fix: set.
- [B62][S3][S] Search 48 high, hint "Search classes", icon 20, bottom 10 (`:74-85`). Board: 46, "Search", icon 18, bottom 8. Fix: R4.
- [B63][S3][S] Swipe hint 13, top 4, bottom 6 (`:90-93`). Board: 12, top 0, bottom 8. Fix: set.
- [B64][S3][S] Row padding 12 (`ruled.dart:41`), no gap above counts. Board: 11, 3. Fix: pass values.

### New class (`screens/new_class_screen.dart`, golden; `widgets/class_dot.dart`)
- [B65][S1][S] Three swatches: Clay #D0663B, Amber #C99A1E, Rose #CC4F7A (`class_dot.dart:8,9,12`). Board: #6E5BD0, #2A9FC0, #7B5A43, chosen to stay clear of the app's red and yellow meanings. Fix: change the values, regenerate goldens. Classes with a stored old colour keep it; a class with no stored colour shifts, because its colour is picked by id.
- [B66][S2][S] Hex field 112 wide, about 49 high (`:239,250`). Board: 92x36. Fix: `SizedBox(width: 92, height: 36)` with vertical padding 8.
- [B67][S2][S] Slider thumb solid ink, no ring (`:275`). Board: 26 paper fill, 3 ink border. Fix: small `SliderComponentShape`.
- [B68][S3][S] Gradient is 7 HSV stops at 0.78/0.78, brighter (`:266`). Board: `#d23c3c, #d2a03c, #7ab43c, #3cb48c, #3c8cd2, #7a3cd2, #d23c96, #d23c3c`. Fix: use those.
- [B69][S3][S] Swatch row pitch 52 (`:202`). Board: row-gap 14, pitch 54. Fix: 7 vertical padding.
- [B70][S3][S] Custom box margin top 12, gap 10 (`:231,234`). Board: 18 and 14. Fix: set.
- [B71][S3][S] Student buttons 16/700 (`:291-300`). Board: 15/700. Fix: `textStyle` in `_studentButton`.
- [B72][S3][S] Check white (`:214`). Board: #FBFBF8. Fix: `p.paper` on the light palette; see D11 on the tick colour.
- [B73][S3][S] Preview and Students labels 6 below (`quiz_form.dart:192`). Board: 8. Fix: `FieldLabel(bottom:)`.

### Delete class (`widgets/delete_class_sheet.dart`, golden)
- [B74][S3][S] Sheet padding 18, bottom 16 (`:90`). Board: 20, 26. Fix: R1, R17.
- [B75][S3][S] Keep this class 16/700 (`:128`). Board: 17/700. Fix: R16.
- [B76][S3][S] Title no tracking, 1.3 (`:94`); body lh 1.3 (`:98`). Board: -0.01em, 1.2; 1.5. Fix: R9, R11.
- [B77][S3][S] Handle area (`theme.dart:149`). Fix: R15.

### Import guide (`screens/import_guide_screen.dart`, code only)
- [B78][S2][S] Steps wrap under the number, text in one string (`:89`). Board: `<ol>` with hanging indent at 40. Fix: `Row` with a 20 wide number column.
- [B79][S3][S] "Get a blank template" 14/700, no underline, 48 (`:110`). Board: 15/700, underlined, 44, margin 6. Fix: `TextButton.styleFrom` and `TextDecoration.underline`.
- [B80][S3][S] Choose Excel file 16/700 (`:109`). Board: 17/800. Fix: R16.
- [B81][S3][S] Title no tracking, lh 1.3 (`:76`). Fix: R9.
- [B82][S3][S] Table columns equal width (`:94`). Board: sized to content. Fix: `IntrinsicColumnWidth` for the ID column, flex for the rest.
- [B83][S3][S] Note and body lh 1.3 (`:78,102,111`). Board: 1.4. Fix: R11.

### Import check (`screens/import_check_screen.dart`, code only)
- [B84][S2][S] Preview rules stop at the gutter (`:134,181-187`). Board: rules run full width, rows padded 20. Fix: move the preview out of the list's horizontal padding.
- [B85][S3][S] Row count includes heading and title rows (`:138`). Board: "40 rows" adds up to the data rows. Fix: `_rows.length - _heading - 1`.
- [B86][S3][S] Add button 16/700 (`:207-209`). Board: 17/800. Fix: R16.
- [B87][S3][S] Selects min 48 (`:72,149`). Board: 44. Fix: leave at 48 per D13.
- [B88][S3][S] Title no tracking (`:135`). Fix: R9.
- [B89][S3][S] Note lines lh 1.3 (`:126`). Board: 1.4. Fix: R11.

## 5. C. KEEP: the app is right

- C1. Classes: "No classes yet…" and "No class matches." (`class_lists_screen.dart:70,97`). Empty states, spec's "E stays".
- C2. Classes: **Import Excel**, where the board says Import CSV (`:129`). Spec section 3 overrides.
- C3. Class screen: "No students yet", "No student matches." (`class_list_screen.dart:189,228`). Empty states.
- C4. Class screen: swipe to remove, Import Excel, Add student, hint (`:225,235-258`). Spec Part 1 keeps these **until part 3 replaces the screen**. Remove them when the dashboard lands.
- C5. Hidden scores off by default in all lists (`app_state.dart:71`). Spec Part 1.
- C6. New class: buttons disabled until valid, and "Type a colour like #1F8F8F." (`new_class_screen.dart:311-314`). Disabled and error states.
- C7. New class: next-colour start (`:41`). Keeps classes visually apart when the teacher doesn't choose.
- C8. Edit class: "Name and colour change when you save" (`:309`). Tip: students save at once, and this says so.
- C9. Edit class: Remove sheet, Add dialog's returning-student notice, and blocked ID edit (`class_list_screen.dart:378-382`, `edit_student_sheet.dart:43-45`). Spec Part 1.
- C10. Delete class: "Its N sheets are removed from… The quizzes stay.", hiding Export and the scores line with no sheets, "Delete class", "None", and "Export which quiz?" (`delete_class_sheet.dart:18-36,103-130`). Kept warnings and states.
- C11. Delete class after delete: lands on the first route, which is the shell, with the Classes tab still selected. The older list's "lands on Home" is out of date. This matches the board, but check it after A10 moves `_tab`.
- C12. Report: footnotes for To check, No key and Not matched, plus "Varies" and "Passed (70%)" (`student_report_screen.dart:75-77,143`; `report.dart:58`). Kept notes and multi-mark states.
- C13. Report: "Exports include full student names…" (`:85`). Kept warning.
- C14. Report and Dan: Average red below pass (`:138`). Dan's board shows 58% in ink while every other below-pass value is red; see D12.
- C15. Item analysis: class dot and name (`:75-78`). Needed: a quiz can have several classes and the screen shows one.
- C16. Item analysis: "Exports show names and IDs", empty note, "All N above 75%", "Wrong answers are spread out", no dark card when nothing was missed, export disabled when empty (`:81,94,115,140,236,54`). Kept warning and states.
- C17. Settings: Beep and Vibrate as switches, where the board has checkboxes; see D10.
- C18. Bottom bar: "Make a quiz first, then scan its sheets." (`home_shell.dart:37`). Spec section 2.
- C19. Import guide: red problem line, Choose disabled while busy (`import_guide_screen.dart:79-82,109`). Spec section 3.
- C20. Import check: Name select always shown, Excel tab only with several tabs, "Returning ·", ID-length, mixed-length and also-in warnings, "No students to add" (`import_check_screen.dart:108-119,142,167,191,209`). Spec section 3.
- C21. Import check: each left-out row on its own line with "Row N: ID X is used more than once" (`:105`). Spec wording; a teacher can scan a list.
- C22. Import result dialog after adding (`class_list_screen.dart:96-117`). Reports every row, plus the short-ID warning.
- C23. Student IDs digits only, no dashes. Spec.
- C24. Touch targets 48, where boards draw 34-44. See D13.
- C25. Large-text wraps and stacks (`page.dart:9`, `quiz_form.dart:284`). Accessibility; boards show one text size.

## 6. D. BOARD PROBLEMS and my resolution

- D1. **"Mathematics" heading**, StudentReportAna and Dan. The app has no subject and shouldn't get one: a class can take Math and Science. Resolution: use a plain "Quizzes" group label (A27). Update both boards. The ReportCard boards are worth the same check.
- D2. **Dashed IDs** (2026-0104), all boards. IDs are digits only, because the sheet has bubbles. Resolution: spec says samples only. Change the boards to digits so they stop misleading builders.
- D3. **"Cruz, Ben" and "sorted by last name"** imply a surname field; the app has one `name`. Resolution: no schema change. Display as stored. Sort key = text before a comma if there is one, else the last word, via a new `lastNameKey()` beside `foldName`. Accept that "Dela Cruz" typed as "Juan Dela Cruz" sorts under Cruz. Spec's import preview already stores "Dela Cruz, Juan".
- D4. **"Q1, Q2, Q3" mean quizzes on one tab and questions on the next (Q7).** And 3 columns of 50 can't hold 10 quizzes. Resolution: keep the labels, as there's no room for names, but put each quiz's number and full name in the semantics and a long-press tooltip. Show the newest 3 columns, oldest of those first, numbered by position in the class (Q8 Q9 Q10). The Quizzes tab shows them all. Passed-by-quiz uses the same 3.
- D5. **The summary bar has nowhere for sheets to check.** 24 + 8 + 8 = 40, yet the same card says 3 to check, and spec's anti-goal says no score while anything is left to check. "24 of 32 passed" has the same flaw. Resolution: a fourth yellow segment "3 to check", with below = scored - passed. Passed denominators are scored sheets ("24 of 29 passed").
- D5b. **"Done" and "2 absent" have no data behind them.** Nothing records that a quiz is finished. Resolution, with no schema change: Done when nothing is left to check and either everyone has a sheet or a newer quiz exists for this class. Then unscanned students are "N absent". Otherwise show "N of M scanned". Home's Done is looser (any sheet, nothing to check); align it.
- D6. **"Missing 10" isn't defined,** and no cell states exist for No key, Not matched or Not scanned. 8 not scanned on Q3 doesn't explain 10. Resolution: Missing = students with at least one Missed result across the shown quizzes; To check = at least one to-check or not-matched result. Cells: Not scanned (nobody in the class yet) a muted dash; No key a check when hidden and a muted dash when shown; Not matched the yellow tile.
- D7. **Dashboard can't fit a small phone.** Board pins header, card, tabs, search, chips, column header, legend and bar: about 560 of 844, leaving about 6 rows on 844 and almost nothing on 640. Resolution: the whole page scrolls; only the tabs and column header stick. Legend goes at the end of the list.
- D8. **Where quiz rows go.** ClassQuizzes links the scanning quiz to Quiz and Done quizzes to Results; FlowMap says "A quiz in the Quizzes tab opens that quiz". Resolution: follow the board, as it serves the need better: unfinished opens Quiz, Done opens that class's Results. Update the FlowMap sentence.
- D9. **Classes board** links only Malunggay to the dashboard and the others to Results (likely prototype shortcuts). Also still says Import CSV, and its button has no target. Resolution: all rows open the dashboard (app already does); fix the board.
- D10. **Settings mixes controls:** native checkboxes for Beep and Vibrate, a switch for Privacy. Resolution: switches for all three (R7), matching what the app already does. Update the board.
- D11. **Colour names and contrast.** "Clay" is violet, "Amber" is cyan, "Rose" is brown, and those names become screen-reader labels. A paper tick on Amber is 2.97:1. Also Kamagong is #3A7BD5 on Classes and #6E5BD0 on MovedSheets, and Apitong's #3D6E8C isn't in the palette (fine as a custom colour). Resolution: label them Violet, Cyan, Brown. Choose the tick colour by luminance so it stays above 3:1.
- D12. **Dan's Average is ink at 58%** though the same board and StudentsShown use red for below pass. Resolution: the app's red, update the board.
- D13. **Tap targets below 48:** filter chips and Show scores 34, tabs 38, Edit and Remove 40, selects 44. Resolution: draw at the board's size and keep the 48 tap area with transparent padding, as the swatches already do (`new_class_screen.dart:202`).
- D14. **No boards for** Add student, Edit student, Remove student, Paper size picker, restore confirm. The app uses dialogs, and no board shows a dialog. Resolution: bottom sheets in DeleteClass's style, with R3 fields. Effort S each. Add boards after.
- D15. **75% or pass mark?** Item bars look like a 75% rule, but the 59% and 78% samples fit either. ClassHard and the tick say target. Resolution: 75% fixed, as a teaching target distinct from pass mark.
- D16. **"Type names" has no destination,** and the new dashboard has no Add student. An empty class is a dead end after part 3. Resolution: after creating, open Edit class with Add student open. Dashboard empty state: "No students yet" and an Edit class button.
- D17. **Share PDF and Print link to the A4 board,** but both are system actions, and the system print and share screens already preview. Resolution: treat as prototype shorthand and build no preview. Update the FlowMap note.
- D18. **Report rows aren't tappable on the board,** so a To check row leads nowhere. Resolution: keep rows with a sheet tappable with a chevron (`student_report_screen.dart:179-183`), and add the chevron to the board. Otherwise the teacher can't reach that sheet from here.
- D19. **No dark boards.** Settings offers Dark, yet every board is light (no dark values in 40+ files). The app's dark palette is reasonable and consistent. Resolution: approve `Palette.dark` as the target, with these rules:
  - Scan circle stays `ink`, glyph `paper`: yellow on light ink is 1.15:1.
  - Reteach card uses `soft` (#24272A) with light text, so the yellow label reads; today `ink` flips it to a pale card.
  - Off switch: track `outline`, thumb `ink`.
  - Dots: add a 1px `outline` ring in dark for Navy (2.04:1) and Rose (2.9:1).
  - Answer chip fill: fixed white at 14% on that card.
- D20. **Sheets differ:** radius 22 (Delete), 24 (EditQuizConfirm), 26 (Backup); handles 40x4, 40x5, 44x5; titles 23, 24, 26. Resolution: 22, 40x4, 23, as the app's theme has. Change the boards. Backup title stays 26 only if the owner prefers it; the app has 26 today.
- D21. **Input borders differ:** #C9CCD0 on New class and Edit class, #5A5F65 on Import and Backup. Outline is 1.6:1 on paper, below the 3:1 a control boundary needs. Resolution: #5A5F65 for every text input and select; buttons keep outline. R3's theme sets this in one place.
- D22. **Yellow "only means needs you"** (`theme.dart:3`), yet the Scan glyph is yellow. Resolution: keep the board. The Scan glyph is the one brand exception; note it in the theme comment.
- D23. **Show scores when the Setting is on** isn't shown. Resolution: start from the Setting, button toggles for this visit only, on both this screen and Results.

## 7. Older differences list: what changed

Fixed since then, for my boards: bottom bar has Scan, gear on Home, Privacy switch, Edit class list and delete, "Save changes", removal keeps scores, Excel import.

Still true: swipe says Rename, classes icon missing, three swatches wrong, hex width, all dashboard items, "Stays on this phone" box, Backup and Restore rows, item analysis items, report row layout, "Report card".

Now wrong:
- "Exports show names and IDs" on Settings is no longer app-only: the board has it now, so the code comment at `settings_screen.dart:287` is out of date.
- "Delete lands on Home": it stays on the Classes tab (C11).
- Beep and Vibrate "soft squares" is now true of all rows (A15).
- Bottom bar is not simply "matched": see B9, B10, A18.

## 8. Suggested order

1. Theme and shared widgets: R1-R17, including `SearchField` and pills. Then B65 colours. My rough estimate: about a day, clearing about 40% of the items.
2. `AppBottomBar` on Settings and dashboard (A10, A14), then scan button (B9, B10, A18).
3. Settings, Backup, Classes, Report row. All S.
4. Item analysis (B21-B35).
5. Dashboard (A1-A13), after D3, D5, D5b, D6, D7 are agreed. L overall, no schema change.
