# Canvas vs app: every difference found

Checked on 2026-11-06 against master `086fb5b` and canvas version 75, by reading the board files and the
app's code. Nothing was checked on a running phone or on paper, so look items come from the code only.
Sample names and numbers, and the planned new row, are left out.

Tags: **B** behaviour or flow, **M** on the board but not in the app, **E** in the app but not on the board,
**W** wording, **L** layout, **V** look.

Across all boards: student IDs show a dash on the boards (`2026-0104`); the app's import accepts digits only.

## Navigation

- **L** Bottom bar. Canvas: Quizzes, Scan (raised round button), Classes. App: Quizzes, Classes, Settings, with no Scan button. `home_shell.dart:21-25`
- **B** Scan from anywhere. Canvas: the bar opens the scanner. App: the scanner needs a quiz, so it opens only from a quiz or a quiz card. `quiz_screen.dart:135`, `quizzes_screen.dart:249`
- **B** Settings. Canvas: gear on Home, back arrow returns to Home. App: third tab, no gear, no back arrow. `quizzes_screen.dart:43-58`, `home_shell.dart:24`
- **B** Class dashboard. Canvas: Students, Quizzes and Hard questions tabs, with the bar still visible. App: no tabs, and the class screen covers the bar.
- **B** Edit class leads to Delete class on the canvas. App: the pencil and swipe "Rename" open a form with no Delete; delete is only by swiping in Classes.
- **B** Share PDF and Print. Canvas: open the A4 card page. App: open the system share or print menu directly. `student_report_screen.dart:354,360`
- **B** Print sheets. Canvas: opens the answer sheet page. App: goes straight to the system print dialog. `quiz_screen.dart:162`, `quiz_options_sheet.dart:66`
- **B** Delete class, then Export. Canvas: goes to Results. App: also asks which quiz when there are several. `delete_class_sheet.dart:221-233`

## Home (Main)

- **L** Header icons. Canvas: Settings, Search, New quiz. App: Search, New quiz. `quizzes_screen.dart:44-58`
- **M** "Scanning" status pill on the card. `quizzes_screen.dart:175-215`
- **V** Card. Canvas: grey with a yellow pill. App: yellow with a dark pill. `quizzes_screen.dart:171,202`
- **W** Pill. Canvas: "3 to check". App: flag and "3"; the words are only for screen readers. `quizzes_screen.dart:204-205`
- **B** Quiz name on the card. Canvas: plain text. App: tappable. `quizzes_screen.dart:216-221`
- **E** Search field, and "No quizzes yet. Make one to print." `quizzes_screen.dart:61-82`
- **L** Coming up row. Canvas: count, "No key" and a "Not printed" pill. App: count, then only one of those two, inline. `quizzes_screen.dart:130-135`
- **L** Marked rows. Canvas: "Done" or "2 to check" pill. App: class average % or a chevron, which also shows scores on Home. `quizzes_screen.dart:110-112`

## Quiz

- **M** "Scanning" status pill. `quiz_screen.dart:70-81,192-202`
- **L** Strip. Canvas: fully boxed, icon and chevron on top, value, label below. App: top and bottom rules, label first, icon beside the value. `quiz_screen.dart:377-411`
- **L** Class rows. Canvas: flag pill and chevron; "Not started" pill, not tappable. App: average % and chevron, or a dash; a class with no sheets opens Scan. `quiz_screen.dart:258-264`
- **V** Hardest card. Canvas: outlined, icon in a grey square. App: filled, bare icon. `quiz_screen.dart:271-283`
- **V** Bottom class selector. Canvas: bordered 64px box, chevron always, 64px scan button. App: 56px, no border, chevron only with several classes. `quiz_screen.dart:316-348`
- **E** "Answer key" button replaces the scan row when no key is set. `quiz_screen.dart:304-309`
- **E** "Print one copy, then photocopy the rest." and a sheet preview. `quiz_screen.dart:216-220,297`
- **E** "Scan which class?" sheet. `quiz_screen.dart:88`

## Scanner (Scan, ScanProblems)

- **W** Saved card. Canvas: "20/20 answers read". App: **the score and percent**, such as 14/20. `scan_screen.dart:323-333`
- **W** Check pill. Canvas: "3 to check". App: flag and number. `scan_screen.dart:277-280`
- **B** Sound button. Canvas: one icon. App: cycles four modes. `scan_screen.dart:201-244`
- **E** Camera hint "Hold the phone over the sheet", and a class picker when opened with no class. `camera_pane.dart`, `scan_screen.dart:167,356-389`
- **M** "Can't read this sheet" card with Retake. App: the engine's raw message in a banner, such as "markers disagree…". `scan_screen.dart:95-98`
- **M** "No student ID" card with Set aside and Pick student. App: saved and shown as "Student ID not on the list"; tapping opens the check screen. `scan_screen.dart:110-114,341-351`
- **M** "Unknown ID" card with Add to class and Pick student. `scan_screen.dart:112-113`
- **E** "Check Q9 / Tap to fix now" card. `scan_screen.dart:111,325`
- **B** Already scanned. Canvas: card with the saved time, Keep first and Replace. App: a dialog with no time. `scan_screen.dart:24-34`
- Not checked: the exact buzz pattern.

## Results

- **M** Search field. 
- **M** "Show scores" and hidden scores. App: always shows scores. `results_screen.dart:298-302`
- **B** Chips. Canvas: Last name, To check, Missing. App: exclusive views A–Z, Score, N missing. `results_screen.dart:43,130-134`
- **B** Tapping a to-check row. Canvas: Scanned sheet. App: the student report; only unmatched sheets open the sheet. `results_screen.dart:306-309`
- **L** Header. Canvas: class pill, 32/40 with an icon, Check not tappable. App: dot and name, no icon, Check opens the check screen. `results_screen.dart:109-121,246-262`
- **L** Rows. App adds a leading flag, check or x icon. `results_screen.dart:283-292`
- **L** Score-band labels. App adds counts. `charts.dart:100`
- **B** Export. App: disabled with no sheets, and saves a CSV directly. `results_screen.dart:94`

## Scanned sheet

- **M** Class chip beside the ID. `student_sheet_screen.dart:38-39`
- **M** Person icon that opens the student's report.
- **M** Photo card with scan date and time, View and Rescan. App: a 200px photo that opens full screen. `student_sheet_screen.dart:54-66`
- **M** Right, Wrong, To check strip. App: big score and %. `student_sheet_screen.dart:43-52`
- **B** Fixing an answer. Canvas: on this screen, with A–D and "Leave blank". App: "Fix" opens another screen. `student_sheet_screen.dart:84-98`
- **L** All answers. Canvas: two-column grid with circles and a legend. App: one-column list. `student_sheet_screen.dart:116-139`
- **B** Canvas: "Save and re-score" footer. App: fixes save at once.
- **E** Handwritten name crop. `student_sheet_screen.dart:67-77`

## Answer key

- **B** "Hard items". Canvas: always. App: only once a sheet has a score. `key_screen.dart:207`
- **W** Canvas: "All 20 questions". App: "Scroll for Q11–Q20", over 10 questions. `key_screen.dart:200-201`
- **E** First-time screen, "N to fix", "? tap to fix", and Save disabled until fixed. `key_screen.dart:145-162,182,244,329-342`
- **V** Letter pill gap. Canvas: 6px. App: 2px. `key_screen.dart:271`

## Quiz options

- **B** Duplicate. Canvas: goes to New quiz. App: makes "(copy)" and opens Edit; leaving without saving deletes it. `quiz_screen.dart:54-64`
- **B** Export results. App: also asks which class when there are several. `results_screen.dart:20-41`
- **V** Canvas: grey icon tiles, no chevrons. App: bare icons, chevrons on Edit and Export. `quiz_options_sheet.dart:36,65,70`
- **E** Edit, Duplicate and Export hidden when they can't apply.

## Edit quiz and its confirm

- **L** Header. Canvas: centred title. App: "Nothing changes until you save" beside the X, eyebrow, and the quiz name as the title. `edit_quiz_screen.dart:354-358`, `quiz_form.dart:288-310`
- **W** App adds "and refreshes their report cards". `edit_quiz_screen.dart:373-374`
- **W** Print warning. Canvas: under Number of questions and Choices. App: another sentence, under the count only, when locked. `edit_quiz_screen.dart:255-256`, `quiz_form.dart:549-550`
- **V** Pass mark. Canvas: chips 50, 60, 70, 80, Custom with a typed value. App: a ±5 stepper and chips 50, 60, 70, 75, 80, with no Custom. `quiz_form.dart:553-580`
- **E** "Student ID digits" stepper. `quiz_form.dart:495,604-618`
- **W** Mix question types subtitle. `quiz_form.dart:485-491`
- **L** Classes. Canvas: collapsible, Answer key after it. App: always open, Answer key before it. `quiz_form.dart:496-498`, `edit_quiz_screen.dart:387-396`
- **W** Key row. Canvas: "20 of 20 set / Edit key". App: "20 of 20 answers set / Change letters or scan a new key sheet". `edit_quiz_screen.dart:322-325`
- **M** "More options" with date, instructions and sheets per page. App: Date at the top level, the other two absent. `quiz_form.dart:499`
- **V** Delete. Canvas: red link. App: "Danger zone" and a red-outlined button. `edit_quiz_screen.dart:402-405`
- **E** Footer "Saving re-scores N sheets…". `edit_quiz_screen.dart:363`
- **M** "Save these changes?" sheet listing each change. App: saves a pass-mark or class change at once. `edit_quiz_screen.dart:259-297`
- **B** Changed choice type on a printed quiz. Canvas: can be saved with a warning. App: only offers a new copy. `edit_quiz_screen.dart:271-273,300-310`
- **E** "Change the questions?" with "Change and clear key". `edit_quiz_screen.dart:275-279`

## Delete quiz

- **W** Canvas: "Student summaries to redo". App: "Report cards to redo". `delete_quiz_sheet.dart:155`
- **W** Classes affected. Canvas: short names. App: full names. `delete_quiz_sheet.dart:156`
- **B** Export first. App: closes the sheet and asks which class when several. `delete_quiz_sheet.dart:169-173`
- **E** With no sheets, Export is hidden and the button reads "Delete quiz". `delete_quiz_sheet.dart:162,179`

## New quiz, sections open

- **L** Header. Canvas: centred title. App: "Takes about a minute" and a large left title. `new_quiz_screen.dart:526-528`
- **V** Custom count. Canvas: pill shows the number. App: "Custom", with a field and hint below. `quiz_form.dart:510,522-546`
- **V** Pass mark: same difference as Edit quiz. Canvas also has an input "Any number from 1 to 100".
- **E** "Student ID digits" stepper. `quiz_form.dart:495`
- **L** Classes, Answer key and More options are collapsible on the canvas and always open in the app. `quiz_form.dart:499-503,644-645`
- **W** Canvas: "Show all 11 classes". App: "See all N classes". `quiz_form.dart:644-645`
- **W** "Set it later" and "Mix question types" subtitles. `new_quiz_screen.dart:578`, `quiz_form.dart:487`
- **E** Footer such as "20 questions · 1 class · 40 students · prints 1 sheet on A4". `new_quiz_screen.dart:555-563`
- **B** Create and print. App: prints, opens the quiz, then opens the Answer key unless "Set it later". `new_quiz_screen.dart:487-503`
- **M** "Instructions for students" (160 characters, prints on every sheet).
- **M** "Sheets per A4 page": 1, 2 or 4.
- **V** Date field style; the exact format wasn't checked. `quiz_form.dart:693`

## Quiz sections

- **V** Section count. Canvas: text with ±. App: a typed field too. `sections_editor_screen.dart:204-219`
- **B** Remove. App: only with more than one section and when editable. `sections_editor_screen.dart:167`
- **E** Old types labelled "(kept as it is)". `sections_editor_screen.dart:178,192-195`

## Classes

- **V** Swipe. Canvas: "Edit" and "Delete" with icons. App: text "Rename" and "Delete". `class_lists_screen.dart:166-167`
- **V** "11 classes" icon missing in the app. `class_lists_screen.dart:121-125`
- **E** "No classes yet…" and "No class matches." `class_lists_screen.dart:131,158`

## New class

- **V** Colours. Canvas: Clay #6E5BD0, Amber #2A9FC0, Rose #7B5A43. App: #D0663B, #C99A1E, #CC4F7A. These canvas colours moved away from red and yellow on purpose. `class_dot.dart:5-15`
- **V** Palette icon on "Colour" missing. `quiz_form.dart:186-194`
- **V** Hex field width. Canvas: 92. App: 112. `new_class_screen.dart:171`
- **B** Create class disabled until valid, with an error line. `new_class_screen.dart:242,245`
- **B** "Type names" saves the class at once and opens it empty, with no typing step. `new_class_screen.dart:98-101,282-283`

## Delete class

- **B** Scores warning and Export show only when there are sheets. `delete_class_sheet.dart:302-324`
- **E** "Its N sheets are removed from… The quizzes stay." `delete_class_sheet.dart:306-307`
- **W** Quizzes affected lists all names, or "None". `delete_class_sheet.dart:301`
- **B** Delete lands on Home wherever you started. `delete_class_sheet.dart:260`

## Class dashboard (Students, StudentsShown, ClassQuizzes, ClassHard)

- **M** Tabs: Students, Quizzes, Hard questions.
- **M** Summary card for the newest quiz, with a passed, below and not-scanned bar, and a "Passed, by quiz" chart.
- **M** Show and Hide scores. App: averages always show. `class_list_screen.dart:251-254`
- **M** Chips: Last name, To check, Missing.
- **L** Columns. Canvas: per-quiz columns with a status or score. App: one Average column. `class_list_screen.dart:169-181,240-256`
- **M** Legend footer.
- **L** Header. Canvas: dot, 26px name, "40 students". App: "CLASS" eyebrow, 30px name, count with no word. `class_list_screen.dart:130-146`
- **E** Chart icon to the latest quiz's Results. `class_list_screen.dart:109-115`
- **E** "Import CSV" and "Add student" here. Canvas: on Edit class. `class_list_screen.dart:195-218`
- **E** Swipe to remove a student. `class_list_screen.dart:185,235`
- **M** ClassQuizzes board: no such screen.
- **M** ClassHard board: no such screen. Item analysis opens only from a quiz or key. `quiz_screen.dart:277`, `key_screen.dart:213`

## Edit class

- **M** Student list, search, per-student Edit and Remove, Add student, Delete this class. App: name, colour and preview only; **a student's name or ID can't be edited anywhere**. `new_class_screen.dart:278`
- **B** Removing a student. Canvas: "keeps their past scores in reports". App: **their sheets go back to unknown and lose the score until matched again**. `class_list_screen.dart:296-300`
- **W** Canvas: "Save changes". App: "Save". `new_class_screen.dart:243`
- **B** Save returns to whichever screen opened it.

## Item analysis

- **W** Quiz name. Canvas: uppercase eyebrow. App: sentence case. `item_analysis_screen.dart:65`
- **E** Class dot and name. `item_analysis_screen.dart:75-78`
- **V** Export icon. Canvas: upload arrow. App: download arrow. `item_analysis_screen.dart:52-54`
- **V** "Reteach first". Canvas: yellow with a flag. App: grey caps, no icon. `item_analysis_screen.dart:226-228`
- **L** Score. Canvas: big Q, right-aligned 28px score. App: 40px Q with "9/32 got it right" beside it. `item_analysis_screen.dart:230-233`
- **V** "Answer C" chip. Canvas: filled. App: outlined. `item_analysis_screen.dart:253`
- **B** Dark card only when the hardest question has a wrong answer; otherwise "Wrong answers are spread out." `item_analysis_screen.dart:115,236`
- **M** 75% target tick and legend. `item_analysis_screen.dart:120-126,161-195`
- **L** Row. Canvas: one line with "chose B". App: two lines, with a people icon and the letter. `item_analysis_screen.dart:161-195`
- **B** Red. App: below the quiz's pass mark. The board looks like below 75%, though that isn't certain. `item_analysis_screen.dart:150`
- **E** "Exports show names and IDs. Staff only.", "All N above 75%", and an empty state. `item_analysis_screen.dart:94`
- **B** Back returns to whichever screen opened it.

## In-app student summary

- **W** Canvas: "Student summary". App: "Report card". `student_report_screen.dart:325`
- **M** Subject heading "Mathematics". The app has no subject at all.
- **L** Row. Canvas: big "16/20" with "80% · Passed". App: big "80%" with "Passed", and "16 of 20 right" in the subtitle. `student_report_screen.dart:417,429,434-440`
- **B** Rows with a sheet are tappable in the app. `student_report_screen.dart:442-446`
- **E** Footnotes for To check, No key and Not matched; "Pass mark: Varies". `student_report_screen.dart:406`
- **E** "Exports include full student names and IDs…" `student_report_screen.dart:348`

## Settings

- **M** Privacy: "Show scores in lists" switch.
- **V** "Stays on this phone": canvas box, app plain row. `settings_screen.dart:249-258`
- **L** Backup and Restore: canvas rows with chevrons, app outlined buttons. `settings_screen.dart:263-266`
- **E** "Exports show names and IDs. Staff only." `settings_screen.dart:268`
- **V** Beep and Vibrate icons: canvas soft squares, app plain. `settings_screen.dart:224,230`

## Printed student summary (ReportCard)

- **W** Canvas: "Student summary". App: "Report card". `report_card_pdf.dart:55`
- **L** School. Canvas: on the title line. App: write-on line above the title. `report_card_pdf.dart:52-55`
- **L** School year. Canvas: "S.Y. 2026–2027 · Issued Nov 4, 2026". App: "School year" write-on line, then the date. `report_card_pdf.dart:59-63`
- **W** Issue date: "Nov" on the canvas, "November" in the app. `report_card_pdf.dart:63`
- **V** Labels and captions: ink on the canvas, grey in the app. `report_card_pdf.dart:71-75,126`
- **V** Rules: 1px on the canvas, 1.5pt in the app. `report_card_pdf.dart:36,49`
- **V** Row separators: dotted ink on the canvas, grey in the app. `report_card_pdf.dart:32-38`
- **V** Remarks box: dotted, square, "[Remarks]", 76px on the canvas; solid, rounded, empty, 110pt in the app. `report_card_pdf.dart:114-117`
- **V** "Below pass" and "Missed": bold ink on the canvas, red in the app. `report_card_pdf.dart:93`
- **W** Different pass marks: "Passed (70%)" and "Pass marks: 60%, 70%" in the app. `report.dart:58-60`, `report_card_pdf.dart:100-103`
- **E** Note about quizzes left out of the average. `report_card_pdf.dart:106-110`
- **M** Footer "Generated with BubbleLibre".
- **L** Margins, page size (A4 only on the canvas, A4 or Letter in the app), and possible second page. `report_card_pdf.dart:44-46`
- **L** Signature gap: 48px and 36pt. `report_card_pdf.dart:121`
- **L** Student ID columns: 22/30/22 and 24/30/16. `report_card_pdf.dart:68-70`

## Answer sheets

Known and not started: two half-page sheets (with a cut line) and four per page (up to 10 items) can't be
produced. The app always prints one sheet per page. `pdf.dart:27`, `layout.dart:12`

- **M** Header line "20 items · A–D · date", and the small mark. `pdf.dart:78-98`
- **L** Quiz name. Canvas: left, under that line. App: centred between the markers. `template.dart:142-144`
- **M** Class name with colour square. The sheet has no class. `quiz_form.dart:161`, `layout.dart:234-243`
- **M** Short code "MQ3·MAL".
- **L** Name and ID. Canvas: left column of 252px. App: full-width name box, ID block below. `layout.dart:241`, `pdf.dart:79-84`
- **W** Labels. Canvas: "NAME", "STUDENT ID". App: "Name:", "Student ID". `template.dart:234`
- **L** ID digits. Canvas: 8. App: 6 by default. `layout.dart:163`
- **L** Digits inside the ID bubbles on the canvas; row labels and empty bubbles in the app. `template.dart:233`
- **L** Letters inside the answer bubbles on the canvas; column headers and empty bubbles in the app. `template.dart:178,213`
- **M** Black tick beside each question number.
- **E** Section title "Choose one". `layout.dart:21`, `template.dart:211`
- **M** "From your teacher" note. The app has no instructions field.
- **M** "Mark" legend with examples, and "Dark pencil · one per row".
- **E** Footer "BubbleLibre template N". `pdf.dart:100-103`
- **V** Corner marks. Canvas: plain squares about 4.8mm. App: 12mm ArUco markers, as ADR-0001 requires.
- **V** Labels: grey on the canvas, black in the app. `pdf.dart:35`
- Four per page also differs: "Nov 9" with no year, "Gr 8 Malunggay", an "Answers" label, ID block beside the answers, and a one-row legend.

## Logo

Option A matches in the mark itself. `mark.svg:3-8`, `brand_mark.dart:28-34`

- **E** Thicker small version at 32px or less, also used for the launcher icon. `mark-small.svg`, `brand_mark.dart:13`
- Launcher icon and wordmark aren't drawn on the board, so they can't be compared. PNG and iOS icons weren't checked.

## Boards that match closely

Nothing beyond the items above: the main order of Answer key, Quiz options and Delete quiz, Quiz sections,
and the Results structure.
