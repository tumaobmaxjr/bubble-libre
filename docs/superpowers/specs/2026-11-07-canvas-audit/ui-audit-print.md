# BubbleLibre print audit: canvas vs printed output

Date 2026-11-06. Branch `tumaobmaxjr/scan-anywhere`, canvas version 1793971656-a6aa. The canvas is the target.
Boards: ReportCard, ReportCardDanLim, AnswerSheet, AnswerSheetQuarter, Logo, BackupExcel.

How it was checked: boards rendered in Chromium; the app's real `pdf.dart` and `report_card_pdf.dart` run in a scratch project and rendered with pdftoppm; marker detection run with the Python engine on those PDFs. Conversions: 1 board px = 0.75 pt = 0.2646 mm.

Item format: `ID [severity] [SAFE/ENGINE on answer sheet] board value → app value (file:line). Fix. Effort S/M/L.`
Paths are under `app/lib/` unless shown otherwise.

## Smallest first step for the answer sheet (no engine risk)

Redraw the sheet's text and decoration in `sheet/pdf.dart` only, and mirror it in `widgets/sheet_preview.dart:65` so the screen preview still matches print. Items: AS1, AS2, AS3, AS4, AS5, AS6, AS7, AS8, AS9. Effort M. Later: AS10 (teacher note), AS11 (ticks).

- Leave alone: `layout.dart`, `template.dart`, the stored template JSON, bubbles, ID block, markers and `engine/`. The parity tests stay untouched and old quizzes reprint with identical bubbles.
- Why it is safe: the engine samples only around known bubble centres (`engine/bubblelibre/scan.py:177-216`), and thresholds come only from bubble scores (`scan.py:440`). Ink can affect a reading only within about 6 mm of a bubble centre (3 mm search + 3.05 mm ring kernel, `scan.py:25,166`). House rule: new ink stays at least 7 mm from any bubble centre.
- Where it goes (mm): the area right of the ID block is empty at every digit count. The 12-digit block ends at x = 103.75 and the questions start at y = 124, with the first title at y = 127.
  - Header: mark at x 22, y 8.9, size 4.2; meta line y 11; quiz name x 22, y 17; class right-aligned at x 188, y 17; rule y 22, x 20 to 190.
  - Side panel: x0 = max(86, last ID bubble centre + 8), y 42 to 118. Legend first; the teacher note joins it in AS10.
- Guard before merging: run `flutter test test/sheet/pdf_test.dart`, then `engine/tests/test_app_pdf.py`; assert `detect_markers` returns exactly 4 at several render sizes. Print and photograph one sheet as a check. This does not need the full paper corpus because no bubble or marker moves.
- Evidence it should hold: the rendered boards, which already contain the mark, class square, legend and letters, gave 0 false markers at 1x to 4x. A false marker would otherwise be refused as "markers disagree". This was on clean renders only, so the guard still has to run on the real PDF.

Result: same reading, same bubbles, but the sheet gains the board's header, labels and legend. Letters inside bubbles, the half page and larger bubbles stay ENGINE work under Phase C (Task 6 and the Task 7 paper gate).

## A. MISSING

### Answer sheet: SAFE
- AS1 [S1] [SAFE] Long quiz name fits its header on the board → no length limit or shrink, so it prints over the markers (`widgets/quiz_form.dart:472`, `sheet/template.dart:143`, `sheet/pdf.dart:111`). Measured on a 61-character name: only 2 to 3 of 4 markers found in most renders, and all 4 are required to read (ADR-0001). Roughly 53 characters reaches the markers (estimated from render width). Fix: in `pdf.dart` scale the quiz name to fit x 22 to 188 (or the space left of the class name), never wider. Effort S.
- AS2 [S2] [SAFE] Meta line "20 items · A–D · Nov 4, 2026", 12px #5A5F65 → absent (`sheet/pdf.dart:88`). Fix: draw it at y 11; items = questions excluding `student_id`; show "A–D" only if all questions share one choice set; date from `quizDay(quiz)` passed by `printQuiz` (`screens/quiz_screen.dart:28`). Effort S.
- AS3 [S2] [SAFE] Small mark at 16px beside the meta line → absent (`sheet/pdf.dart:88`). Fix: draw the `mark-small.svg` geometry as vectors, 4.2 mm tile at x 22, y 8.9. Effort S.
- AS4 [S2] [SAFE] Header rule 1.5px ink under the title block → absent. Fix: 0.4 mm line at y 22, x 20 to 190. Effort S.
- AS5 [S2] [SAFE] Class name with colour square, 13px 800 → absent; a sheet has no class (`screens/quiz_screen.dart:28`). Fix: optional `className` and colour on `sheetPdf`; if the quiz has one class, print them right-aligned at y 17; see D2 for several classes. Effort S.
- AS6 [S1] [SAFE] "MARK" legend, 5 examples, "Dark pencil · one per row" → absent. Fix: draw in the side panel: full disc with green check, then check, X, half fill and dot with red cross; legend bubbles 4.5 mm to match real ones; see D4. Effort M.
- AS10 [S1] [SAFE] "From your teacher" note, 13px with 2px left rule and person icon → absent, and no field exists to fill it (`widgets/quiz_form.dart:161`; NewQuizOpen board has "Instructions for students"). Fix: 160-character field on New and Edit quiz, stored as `instructions` in the quiz spec, which `templateFor` already keeps in `templateJson` (`data/quiz_data.dart:31-34`), so no schema change; read with `specOf`, print at the top of the side panel, hide if blank. Layout ignores unknown keys. Effort M.
- AS11 [S3] [SAFE] Black tick 8×3px left of each question number → absent. Fix: 2×0.8 mm bar ending 1 mm left of the number's left edge, one per row; do it last. Effort S.

### Answer sheet: ENGINE
- AE1 [S1] [ENGINE] Two half-page sheets on one A4, with "Cut here" dashed line and scissors → one sheet per page (`sheet/pdf.dart:27`, `sheet/layout.dart:12`). Fix: Phase C Task 6 and Task 7 (`docs/superpowers/plans/2026-11-04-app-design-v3.md:76-82`), including refusing an uncut photo, which shows the same markers twice. Effort L.
- AE2 [S2] [ENGINE] Four per page, up to 10 items → absent. Fix: only after AE1 passes the paper gate; same format plus a capacity rule (D6). Effort L.
- AE3 [S2] [ENGINE] "Sheets per A4 page" 1, 2 or 4 on NewQuizOpen → absent. Fix: add with AE1, with options that do not fit disabled. Effort M.

### Report card
- R1 [S2] Footer "Generated with BubbleLibre", 11px centred, 22px above the page edge → absent (`sheet/report_card_pdf.dart:43`). Fix: `footer:` on `pw.MultiPage`, 8.25pt ink centred. Effort S.

### Backup Excel
- X1 [S2] "Below pass mark" bold #B3261E → plain (`data/backup_xlsx.dart:55-73,104`). Fix: add a red bold font and xfs (plain and banded); choose them when the Result column value is "Below pass mark". Effort S.
- X2 [S3] "Not scanned" #5A5F65 → plain (`data/backup_xlsx.dart:55-73,104`). Fix: add a grey font and xfs, plain and banded. Effort S.
- X3 [S3] Cell borders #C9CCD0 → none (`data/backup_xlsx.dart:64`). Fix: add a thin border and apply it to all table xfs. Effort S.
- X4 [S3] 18px gap between title block and table → none (`data/backup_xlsx.dart:153`). Fix: add an empty row at the end of `_top`, set `head: 5` in `tab`, and update the row refs in the backup test. Effort S.

## B. NOT FOLLOWED

### Answer sheet: SAFE
- AS7 [S1] [SAFE] Quiz name left, 22px 800 → centred, 4.5 mm cap regular (`sheet/template.dart:143`). Fix: in `pdf.dart` skip that text and draw it at x 22, y 17; use the bold font when SB1 lands. Effort S.
- AS8 [S2] [SAFE] "NAME" above the line, 12px 800 caps grey → "Name:" on the line, black (`sheet/pdf.dart:83`). Fix: draw "NAME" at the top of the name box with 0.08em tracking; line and crop unchanged. Effort S.
- AS9 [S2] [SAFE] "STUDENT ID" caps grey; column letters and digit labels #5A5F65 → "Student ID", all black (`sheet/pdf.dart:35,88-98`, `sheet/template.dart:234`). Fix: in `pdf.dart` uppercase and set #5A5F65 for the ID label, column headers and digit labels; question numbers stay ink. Effort S.
- SB1 [S2] [SAFE] Question numbers and labels 800 weight → regular, because the PDF embeds only the variable font's default instance (`sheet/pdf.dart:26`). Fix: use the bold file from R2 for numbers and labels; `textSizePt` already shrinks anything over budget. Effort S after R2.

### Answer sheet: ENGINE
- E1 [S1] [ENGINE] Letters inside answer bubbles, 12px 700 grey → empty bubbles, headers above (`sheet/template.dart:178,213`, `sheet/pdf.dart:64-72`). Fill scores read the inner 60% of the radius, exactly where a letter sits (`engine/bubblelibre/scan.py:201`). Fix: measure as Task 6 says with `--realism hard`, lighter letters next, otherwise D8. Effort L.
- E2 [S1] [ENGINE] Digits inside ID bubbles → row labels at left, empty bubbles (`sheet/template.dart:233`). Fix: same measurement as E1, together. Effort L.
- E3 [S1] [ENGINE] ID block in left column, answers beside it → ID above, answers below from y 124 (`sheet/layout.dart:18-19`). Fix: new layout in Python and Dart with fixtures, under Task 6. Effort L.
- E4 [S2] [ENGINE] 20 items as 10 + 10 columns → one column until full, right of page empty (`sheet/layout.dart:207-217`). Fix: balance columns in the new format only; old quizzes keep stored layout. Effort M.
- E5 [S2] [ENGINE] Answer bubbles 23px (6.1 mm), pitch 7.7 × 7.9 mm; ID bubbles 20px (5.3 mm), pitch 6.35 mm → all 4.5 mm, pitch 6.5 × 6.0 mm (`sheet/layout.dart:13`). Fix: new values in both layouts, re-run the classifier, paper gate. Effort L.
- E6 [S2] [ENGINE] Name line in a 252px left column → full width (`sheet/layout.dart:244`). Fix: with E3; `name_field` is template data and the app crops it. Effort S within E3.
- E7 [S3] [ENGINE] Bubble outline 1.3px (0.34 mm) → 0.25 mm (`sheet/pdf.dart:63`). Outline darkness is a contrast reference (ADR-0005), so it is not decoration. Fix: change with E5 in `pdf.dart` and `render.py`. Effort S within E5.
- E8 [S3] [ENGINE] ID write-in boxes 5.3 × 5.8 mm → 5.7 × 7.2 mm (`sheet/template.dart:231`). Fix: with E3 and E5. Effort S within E3.

### Report card
- R2 [S1] Title, values, table heads, section heads, "Missed" and stat values 700 to 800 → no bold anywhere; pdffonts shows only AtkinsonHyperlegibleNext-Regular (`sheet/report_card_pdf.dart:23,27`). Fix: `fontTools.varLib.instancer` wght=800 from the bundled font, add `assets/fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf` to the pubspec assets, load it and add a `bold` flag to `style` and `text`. Effort M.
- R3 [S1] Title "Student summary" → "Report card" (`sheet/report_card_pdf.dart:25,55`, `screens/student_report_screen.dart:41,62`, `test/sheet/report_card_pdf_test.dart`). Fix: change the PDF title, document title and file name; the in-app eyebrow is the screen audit's, but change it in the same commit so the two agree. Effort S.
- R4 [S1] Header in one row: title + "[School name]" baseline-aligned, right "S.Y. 2026–2027 · Issued Nov 4, 2026" → stacked write-on line, "School name" caption, title, "School year" line, "Issued November 4, 2026" (`sheet/report_card_pdf.dart:47-66`). Fix: one baseline row, 10.5pt ink for school and date, short month from `months`; S.Y. from issue date with June as the first month. Effort S.
- R5 [S2] School name printed → blank to write on, although the app stores it (`sheet/report_card_pdf.dart:52-53`; pref `backup_school`, `screens/settings_screen.dart:60`). Fix: pass the pref into `reportCardPdf`; if blank use an 80pt write-on line in the title row. Effort S.
- R6 [S2] Title 22px (16.5pt) → 24pt (`sheet/report_card_pdf.dart:55`). Fix: 16.5pt bold. Effort S.
- R7 [S2] "Teacher's remarks" 17px 800 (12.75pt) → 15pt regular (`sheet/report_card_pdf.dart:112`). Fix: 12.75pt bold. Effort S.
- R8 [S1] Subject-level section heading above the table, 12.75pt 800 → no heading (`sheet/report_card_pdf.dart:79-80`). Fix: print "Quizzes" in that style, per D5. Effort S.
- R9 [S2] Below pass and Missed bold ink → regular red #B3261E, which a mono printer or photocopier turns to grey (`sheet/report_card_pdf.dart:19,93`). Fix: bold ink, and remove `_red`. Effort S.
- R10 [S2] Labels and captions ink → #5A5F65 (`sheet/report_card_pdf.dart:53,59,63,71-75,109,126`). Fix: use `_ink` and remove `_muted`. Effort S.
- R11 [S2] Row separators 1px dotted ink → solid #C9CCD0 0.5pt (`sheet/report_card_pdf.dart:18,32-38,94`). Fix: `BorderStyle.dotted` in `_ink` at 0.75pt; last row stays solid. Effort S.
- R12 [S2] Remarks box dotted ink, square → solid grey, rounded 3pt (`sheet/report_card_pdf.dart:114-117`). Fix: dotted `_ink` 0.75pt, no radius; height stays, see K2. Effort S.
- R13 [S3] Top rule and header rule 1px → 1.5pt (`sheet/report_card_pdf.dart:36,49`). Fix: 0.75pt. Effort S.
- R14 [S3] Body 15px (11.25pt) → 12pt (`sheet/report_card_pdf.dart:28,98-104`). Fix: 11.25pt default. Effort S.
- R15 [S3] Padding: page 64/72px (48/54pt); info rows 3pt, heads 3.75pt, rows 4.5pt → 54pt all round, 6pt everywhere (`sheet/report_card_pdf.dart:29,45`). Fix: marginTop 48, marginBottom 48 and a `pad` argument on `text`. Effort S.
- R16 [S3] Info columns 22/30/22/26 → 24/30/16/30 (`sheet/report_card_pdf.dart:68-70`). Fix: use the board's values. Effort S.
- R17 [S3] Gaps: 15pt above headings, 4.5pt below; 30pt above signatures → 16, 18, 44pt (`sheet/report_card_pdf.dart:79,111,113,118`). Fix: 15, 15, 4.5, 30pt. Effort S.

### Backup Excel
- X5 [S3] Title 26px 800 (about 20pt) → 16pt bold (`data/backup_xlsx.dart:59`). Fix: `sz val="20"`. Effort S.
- X6 [S3] Number-column heads right-aligned → left (`data/backup_xlsx.dart:67,100`). Fix: add a right-aligned heading xf for Score, Out of, Percent and the Quizzes number columns. Effort S.
- X7 [S3] Rows 30px (22.5pt) → default 15pt (`data/backup_xlsx.dart:89-94`). Fix: `<sheetFormatPr defaultRowHeight="22.5" customHeight="1"/>` before `<cols>` for table tabs. Effort S.

### Logo
- L1 [S3] Wordmark weight 800, tracking -0.02em → w700 no tracking (`screens/settings_screen.dart:295`). Fix: w800, letterSpacing -0.3. Effort S.

## C. KEEP (app is right)

- K1 Report card keeps a write-on Adviser line rather than the board's "[Adviser name]": no adviser field exists, and a bracket placeholder must never print.
- K2 Remarks height 110pt rather than the board's 57pt: 57pt (20 mm) holds about two handwritten lines. Print no "[Remarks]" text.
- K3 "Pass marks: 60%, 70%", "Passed (70%)" and the left-out-of-average note (`sheet/report_card_pdf.dart:100-110`, `data/report.dart:58-60`): honest for cases the board does not draw.
- K4 Extra result words To check, No key yet, Sheet not matched (`data/report.dart:11-14`): telling a parent "Missed" could be false.
- K5 Letter as well as A4, and `MultiPage` overflow (`sheet/report_card_pdf.dart:43-44`).
- K6 Answer sheet: 12 mm ArUco markers (`sheet/layout.dart:14`; ADR-0001). They carry the template ID. See D1.
- K7 Answer sheet: section titles such as "Choose one" (`sheet/layout.dart:24`): needed on mixed quizzes, which the board does not draw.
- K8 Answer sheet: footer "BubbleLibre template N" (`sheet/pdf.dart:100-103`): traces a loose sheet, small and grey.
- K9 Answer sheet: Letter paper (`sheet/layout.dart:12`).
- K10 Excel: Calibri, not Atkinson (`data/backup_xlsx.dart:57-60`): teachers' PCs do not have Atkinson installed.
- K11 Excel: file name `bubblelibre-backup-YYYY-MM-DD.xlsx` (`screens/settings_screen.dart:74`): named in the v3 plan; the board's title bar is illustrative.
- K12 Excel: opens on Read me, frozen headings, read-only recommended, "(Removed)", rows for unmatched sheets (`data/backup_xlsx.dart:91,181,197,242`): protect restores and data.
- K13 Logo: mark values match the board exactly (`app/assets/brand/mark.svg`, `widgets/brand_mark.dart:25-35`). Android launcher PNG looked at and reads well.
- K14 Logo: thicker small variant at 32 or below and on launcher icons (`widgets/brand_mark.dart:12`, `app/assets/brand/render_icons.py`): the v3 plan asks for it. See D9.

## D. BOARD PROBLEMS (recommended resolution)

- D1 Plain 18px and 14px corner squares cannot carry the template ID that ADR-0001 requires. Keep ArUco; redraw both boards with real markers. Task 6 should find the smallest size that reads, on paper, since v3 says "at scan size".
- D2 Class on the sheet, but one quiz can have several classes and prints one sheet. One class: print it. Several: print a "Class" write-on line with no colour square.
- D3 Short code "MQ3·MAL" is defined nowhere and no one reads it. Drop it; the template footer already traces a sheet.
- D4 "one per row" is false for `multi_select`. Print "Dark pencil" alone when any section is multi-select.
- D5 "Mathematics": no board or app has a subject field, so nothing could fill it. Print "Quizzes" now. Adding a subject is a separate product decision. Change the board.
- D6 Student ID width: the half-page left column (252px, 24px per digit) holds 10 digits, the four-per-page layout holds 8 beside A–D (9 digits needs 350px of 337px), but quizzes allow 4 to 12 (`sheet/layout.dart:17`). Disable formats that do not fit, as v3 already does for question counts.
- D7 Board IDs have 8 digits; the plan's default is 6 (`docs/superpowers/plans/2026-11-04-app-design-v3.md:17`, `screens/new_quiz_screen.dart:40`). Keep 6; relabel the boards as a sample.
- D8 Letters inside bubbles conflict with the calibrated reading and may fail the paper gate. Draw a fallback board now with letters above the columns, as v3 Task 6 anticipates, so that outcome is not a redesign.
- D9 Logo board says "Busy below 24 px" yet draws the regular mark at 24 and at 16 on the sheet. Update the board to use the small geometry at 32 or below, and on the sheet.
- D10 No board for a full-page sheet or mixed types, though v3 sends larger counts to a full page. Treat the first step's header and panel over today's grid as that board; add it to the canvas.
- D11 Same state, two words: the report card says "Missed", the backup says "Not scanned" (`data/backup_xlsx.dart:138`), and "Below pass" vs "Below pass mark". Both follow their boards. Leave them unless the owner wants one vocabulary; say "Missed" on both if so.
- D12 Bracket placeholders ([School name], [Adviser name], [Remarks]) read as literal text. Mark them on the boards as sample data.

## Older differences doc (2026-11-06-canvas-vs-app-differences.md): re-verified

Still true for its Printed student summary, Answer sheets and Logo sections, with these changes:
- Wrong: "Signature gap: 48px and 36pt" is not a difference, since 48px = 36pt.
- Stale line refs: name field is now `sheet/layout.dart:244`, not 241.
- Not listed there and found now: no bold in any PDF (R2), long name over markers (AS1), all of Backup Excel (X1 to X7).
- Launcher now looked at for Android; iOS PNGs still not.

## Not checked

- Nothing on real paper or a phone camera. AS1 and the false-marker result are clean renders run through the Python detector, not the phone engine.
- Report card rendered with the real PDF code and real report classes, but with stubbed quiz and database types.
- The workbook was read from code only; no Excel or LibreOffice here.
- Effort guesses assume the existing tests are updated alongside.
