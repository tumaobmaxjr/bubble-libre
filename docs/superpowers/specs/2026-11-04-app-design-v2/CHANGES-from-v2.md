# Canvas vs repo copy (design-v2 specs/2026-11-04-app-design-v2)

Canvas version 1793801890-5470, read 2026-11-04. 31 screens on canvas, 20 files in repo, no canvas.json in repo.
Direction warning: for most changed screens the canvas is the TERSER, icon-first form (class colour dots, counts as bare numbers). The repo is the WORDIER form. Several repo texts match comments the canvas threads say were done (e.g. Students red-average note). I can't tell which is newer; both are listed as-is. "Repo" = old side, "Canvas" = current side.

## Identical (no change)
DeleteClass, DeleteQuiz, QuizSections, ReportCard (Ana), StudentReportAna. ReportCardBenCruz is identical to ReportCard (Ana) in the repo, but differs on canvas (sample data only, below).

## Real changes (structure, copy, links)

### Class colour dots (new on 8 screens): Main, Quiz, Scan, Results, Students, Classes, EditQuiz, NewQuiz
Each class gets a colour. Dots added: Moss #3E8E5E (Malunggay), Sky #3A7BD5 (Kamagong), Clay #D0663B (Narra), Amber #C99A1E (Acacia), Plum #8E57B5, Teal #1F8F8F, Rose #CC4F7A, plus Olive #7A8B2E, Navy #2E4A7A, Slate #6B7480 in the picker. 10 px dot before class name; stacked overlapping dots on Main quiz rows. EditQuiz and NewQuiz class rows: dot added before the name (otherwise identical). Classes list has 11 dots.

### NewClass (NEW screen "New class (pick a colour)")
- Close X back to Classes. Title "New class".
- "Name" input, sample "Grade 8 Sampaguita".
- "Colour": 10 swatches (Moss, Sky, Clay, Amber, Plum, Teal, Rose, Olive, Navy, Slate), Teal selected with a check.
- "Custom": hex input ("#1F8F8F") + hue slider 0-360.
- "Preview": row with dot + name.
- "Students": two buttons "Import CSV" and "Type names".
- Bottom button "Create class" -> Classes.
- Reached from Classes "+" (new link Classes -> NewClass).

### AnswerSheet (NEW screen "Answer sheet (A4 print)", 794x1123)
Header "BubbleLibre answer sheet", "Math Quiz 3", "20 items", "A-D", "Nov 4, 2026", "Grade 8 Malunggay", "SHEET MQ3 - MAL". Fields "Name", "Signature", "Student ID" (digit bubbles 0-9 per column, with "-"). "How to mark": "Dark pencil or black pen", "One answer per row", "Erase cleanly to change", "Do not fold or staple". "Answers" grid rows 1-20 (A-D). Footer "Keep all marks inside the four black corners", "Page 1 of 1".
Reached from: Quiz print icon, QuizMenu "Print sheets".

### Quiz
- Removed: small "Quiz" eyebrow; "Sheets / Printed" stat; "8 sheets left to scan"; "Classes taking it"; "Add a class" row; "Look closer / Which questions were hard / Q7 was missed by most of the class / Check 3" card; "Scan Malunggay" button; "No sheets scanned yet".
- Meta line "Today - 20 questions - choices A to D" -> three icon chips: "Today", "20 items", "A-D".
- Stat row (3 cells in one bordered box, 22px numbers): "Set / Answer key" (-> AnswerKey), "32/40 / Scanned", "3 / To check" (-> Results).
- Section header "Classes" with an "Add" link (-> EditQuiz).
- Class rows: dot, "Grade 8 Malunggay", progress bar + "32/40", "74%" (-> Results); "Grade 8 Kamagong", "0/38", "—".
- Cards "Hardest: Q7 / 9 of 32 right" and "Scanning / Grade 8 Malunggay" (aria: "Class to scan: Grade 8 Malunggay. Change class"; "Scan Grade 8 Malunggay sheets").
- NEW top-right print icon, aria "Print answer sheets" -> AnswerSheet (sits left of the options icon). This answers the resolved print-icon comments.
- Options icon aria shortened to "Quiz options".

### QuizMenu
- Subtitle "20 questions - 32 of 40 sheets scanned" -> "20" and "32/40" chips.
- "Edit quiz, questions and key" -> "Edit quiz".
- "Print answer sheets again / 8 students have not handed one in" -> "Print sheets"; now links to AnswerSheet.
- "Duplicate for another class / Copies the questions and the key" -> "Duplicate".
- "Also deletes its 32 scanned sheets" -> "Removes 32 scanned sheets". "Cancel" row gone.

### Main (Home)
- Search icon added to header (aria "Search quizzes"), left of "+".
- Yellow card: "In progress" label removed; class chip "Grade 8 Malunggay" (with dot) plus black pill "3" with flag icon (aria "3 sheets to check", -> Results; new link). "Grade 8 Malunggay - 3 sheets to check" line removed. Counter "32 / 40" -> "32 / 40 scanned". "Continue scanning" text button -> 60px round camera-corner icon button (aria "Continue scanning Grade 8 Malunggay") -> Scan.
- Rows: "50 questions - answer key not set" -> "50" + red "No key" (red #B3261E, key icon). "2 classes - 76 sheets" -> "2 classes" + doc icon "76". "Grade 8 Malunggay - 38 sheets" -> "Malunggay" + "38". Same for 40.

### Scan
- "ID 2026-0104 - saved, show the next sheet" -> "2026-0104 - Saved".
- "3 to check" pill -> flag icon + "3", font 15px -> 18px, still -> Results.

### Results
- "Export" text link -> icon button (aria "Export results").
- "Grade 8 Malunggay - 32 of 40 sheets scanned" -> chip "Grade 8 Malunggay" + "32/40".
- "Class average" -> "Average" (74% kept). "To check" -> "Check". "24 / 32" -> "24/32".
- "Score distribution / Pass mark 70%" heading removed. Bin labels "50-69, 70-79, 80-89" -> "50s-60s", "70s ▲ pass", "80s" (<50 and 90+ same). Chart aria now mentions "Pass mark 70 percent".
- Sort: "By name / By score" -> "A-Z / Score"; "Not scanned 8" -> "8 missing".
- Row sub-line "ID 2026-0104 - passed" -> "2026-0104" plus status icon (aria Passed / Needs a check / Below pass). Ben: "1 to check" -> "Check". Footer "Exports include full student names and IDs. Share them only with school staff." -> "Exports show names and IDs. Staff only."

### Students
- Removed: eyebrow "Math Quiz 3"; "40 students - tap a name for the report card"; red-average sentence "Averages in red are below the pass mark (70%) of the latest quiz, Math Quiz 3."; one Results link.
- Added: "Edit class" icon button; "40" + "3 quizzes"; search "Find a student by name or ID"; column header "Student" / "Average"; legend "<70%".
- Rows: "ID 2026-0104 - Average 85%" -> "2026-0104" and "85%". Ben "1" badge (aria "1 sheet to check"). Dan "58%" (aria "58%, below the pass mark"), "below pass mark" text removed.

### Classes
- "11 classes - 383 students" -> "11 classes" and "383 students" as two parts.
- "Swipe a class left to rename or delete it." -> "Swipe left to edit".
- "40 students - 3 quizzes" -> bare "40" and "3" (icons). "1 quiz" -> "1". Test sheets: "5 students - for trying the scanner" -> "5" and "0".
- "Import a class from CSV" -> "Import CSV". New "+" link -> NewClass. Swipe actions have aria "Rename Grade 8 Kamagong" / "Delete Grade 8 Kamagong".
- Delete class sheet: "Delete class and 38 sheets" -> Classes (unchanged).

### ItemAnalysis
- Title "Which questions were hard" -> "Hard questions"; eyebrow "Item analysis" removed; "Math Quiz 3 - 32 sheets scanned" -> "Math Quiz 3".
- Header: key icon (-> AnswerKey) and export icon (aria "Export item analysis"). Bottom "Export item analysis" text removed.
- "Reteach this first" -> "Reteach first". "9 of 32 got it right" -> "9/32 got it right". Paragraph "The answer is C, but 18 students chose B. Likely a shared misunderstanding." -> chips "Answer C" and "18 chose B" (yellow chip). Matches the resolved "too much words" comment.
- Columns: "Got it right" -> "top wrong" and "right". Rows: "answer C - most chose B" -> letter badge "C" and "B" with people icon. Q3 row has no top-wrong. Footer "The other 15 questions were answered correctly by more than 75% of the class." -> "15 more above 75%" with check icon.

### AnswerKey
- The 20 question rows (Q1-Q20, buttons A B C D, hard-row highlights "9 of 32 right" on Q7 and "14 of 32 right" on Q12) are MISSING on canvas. Header, stats (20/20, A6 B5 C5 D4, 32), yellow note, "Tap the correct letter", "Scroll for Q11-20", "Scan key sheet", "Save key" remain. File is 4.4 KB vs 18.7 KB. Likely an accidental loss; verify on the live canvas.

### Settings
- Removed: "New installs start on Light."; "A short tone confirms a saved sheet"; "Useful in a noisy classroom"; "Used for answer sheets and report cards"; the whole "Pass mark / Set for each quiz when you create it / Per quiz" row (resolved comment: "useless").
- Renamed: "When a sheet is scanned" -> "After each scan"; "Printing and grading" -> "Printing".
- Data: "Everything stays on this phone. Nothing is uploaded, and the app works with no signal." -> "Stays on this phone. Works offline."; "Back up everything to a file" -> "Back up to a file"; "Restore from a backup file" -> "Restore from a file".
- Removed: "Moving to a new phone? Send the backup file to it, then restore it here."
- "BubbleLibre 1.0" -> "BubbleLibre" and "Version 1.0" on separate lines.

### Logo
Repo: final single logo page ("BubbleLibre logo", viewfinder-around-bubble mark, app icon, lockups, clear-space, small sizes, variants, colours #FFE14D / #1B1E21 / #FBFBF8, wordmark note). Canvas: "Logo proposals (pick one)", three options: A "Bubble grid" (four bubbles, one yellow; "Keeps continuity with today" / "Busy below 24 px"), B "The mark" (filled bubble with a check; "Clearest at tiny sizes" / "Check is common in other apps"), C "Scan frame" ("Bubble Libre"; "Most ownable, links to the sheet" / "Less obviously quiz"). Intro: "Three directions, same colours. Pick one and I'll refine it into the final mark." The final-logo page is not on canvas.

### FlowMap
Only the "Also linked" footnote changed; appended: "Classes + opens New class (with colour). The print icon on a quiz opens the A4 answer sheet." No new nodes or arrows were drawn for NewClass or AnswerSheet. Everything else identical.

### EditQuiz, NewQuiz
Only the class colour dots (see above). Their text is identical to the repo (NewQuiz already has T / F, Mix question types -> QuizSections, Custom 35 questions).

## NEW screens with only sample-data differences from Ana
- ReportCardCarlaSantos, ReportCardDanLim, ReportCardEllaTan, ReportCardFelixGo: not in repo. Same structure as ReportCard (Ana). Only name, ID (0111, 0115, 0119, 0122), scores, average, "Quizzes taken". ReportCardBenCruz exists in repo as a copy of Ana; on canvas it has Ben's data (IDs 2026-0107, 15/20, 14/20, third quiz "—" with "To check", average 73%).
- StudentReportBen/Carla/Dan/Ella/Felix: not in repo. Same layout as Ana, sample data only, with one structural variation: Ben's Nov 4 row reads "waiting for a check" with a "To check" label instead of a score; Dan and Felix have "Below pass" rows. Ana's Oct 24 "no sheet scanned / Missed" row exists only for Ana.
Sample numbers: Ben 73%, Carla 75%, Dan 58%, Ella 97%, Felix 75%.

## Sample-data-only changes (no structure)
Counts as bare numbers rather than sentences (see Classes, Main). Nothing else was found where only the values changed.

## Canvas notes (canvas.json)
- Orange "Call to check" notes: call1 "mixed question types" ("...still open the existing sections editor. This New quiz form only makes single-type quizzes."), call2 "pass mark on the student list" ("A student's average is shown in red when it's below the pass mark of their latest quiz."), call3 "blanks on the report card" ("[School name]" and "[Adviser name]" stay as blanks to write in by hand).
- call1 is stale: NewQuiz now has "Mix question types" -> QuizSections.

## Comments (16 threads, 2 open)
OPEN
1. Screen: note "Call to check: pass mark on the student list". The user: "implement this comment". Claude reply: "Done. On the student list, an average is now red only when it is below the pass mark of the latest quiz (Math Quiz 3, 70%). Only the number turns red... Dan Lim's 58% ... with a 'below pass mark' label ... A line under the search box explains the red." Reply says done, but the current canvas Students has no explanatory line and no "below pass mark" label (only "<70%" legend and aria text). Thread left open.
2. Screen: note "Call to check: mixed question types". The user: "implement this comment". Claude reply: "Done. New quiz can now make mixed-type quizzes... 'Mix question types' row ... new Sections screen ... Your note on the canvas still says mixed quizzes open the existing sections editor, so you may want to reword it." Done in the canvas (NewQuiz + QuizSections); note text still not reworded.

RESOLVED (all by the user, not sent to Claude)
- Report card > Class average: "dont include this because you are comparing" - done (ReportCard has no class average).
- Settings > BubbleLibre 1.0: "lets improve the icon and the name of the app here" - Settings now "BubbleLibre / Version 1.0"; logo proposals page.
- Settings > Pass mark: "i think this is useless" - row removed.
- Quiz print comments (4): "add a print icon in this quiz page", "lets not put in here but idk where", "dont put it in here just icon for printing", "maybe we put in the right upper corner" - print icon top-right of Quiz.
- Settings > Back up: "if backup exist how can we import this to other device?" - repo has the "Moving to a new phone?" line; canvas dropped it.
- Item analysis: "too much words" - shortened.
- Settings: "i dont like saying like my phone"; "it should be A4 the default" - A4 is shown.
- Home: "apply all the mockup data based on the earlier chat".
- Classes: "lets make a mock up data what if a lot of classes what will be the UI" - 11 classes.
- Settings: "the passing score must be in every time we create a quiz not by default" - Settings pass mark row gone, NewQuiz/EditQuiz have pass mark.
