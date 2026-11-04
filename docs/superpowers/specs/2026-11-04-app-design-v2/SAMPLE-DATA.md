# Sample data

A backup file full of made-up classes, quizzes and scanned sheets, so you can try every screen without scanning anything. All names and IDs are invented. Nothing sample-related is in the app: it is a normal backup, made by the app's own code.

**Make the file** (from `app/`, on the computer): `flutter test tool/seed_sample.dart`. It writes `~/Downloads/bubblelibre-sample.xlsx` (set `BL_SAMPLE_OUT` to write elsewhere). Dates are counted from the day you run it, so run it again any day and the in-progress and coming-up quizzes are current. The data is the same each time. The file is not committed.

**Use it:** copy the file to the phone, then Settings > Restore from a file. **This replaces everything on the phone**, so use a phone or install you don't mind clearing.

## What is in it, and where to look

| Case | Where to look | What you should see |
|---|---|---|
| 11 classes, 7 with a colour (two of them custom), 4 with none | Classes | Each class has a coloured dot beside its name. Sampaguita and Yakal have custom colours; the others use the palette. The 4 with no colour (Mahogany, Doña Nuñez, Rizal, Test sheets) each show a steady colour the app picked. |
| A class with ñ and very long names | Classes > Grade 10 Doña Nuñez | The class name has ñ. Student names are long (4 given names and 2 surnames); they must wrap, not be cut off. |
| A quiz in progress: 32 of 40 scanned, 3 to check | Home, the yellow card | "Math Quiz 3", Grade 8 Malunggay, 32 / 40 scanned, a pill with 3. The pill opens Results. |
| The 3 to check | Results of Math Quiz 3 | **Ben Cruz**: question 7 shows an erased mark (A, light) beside C (dark); Ben meant C. **A student with a double mark on question 12** (B and D both dark). **Unknown student**: a sheet with ID 004291 that is not on the list. |
| Erased and double marks, with close-ups | Math Quiz 3 > Results > Check | A close-up of the row of four bubbles: the erased one light grey, the real one dark; the double mark has two dark. The close-ups are drawn from the same marks the app stored, not photographed (they have no letters). |
| An unknown student | Math Quiz 3 > Results > Check on the "Student ID not on the list" sheet | The sheet read ID 004291. Carla Santos (004219) is on the list; picking her matches the sheet. |
| Evidence photos | Math Quiz 3 > Ana Reyes, Ben Cruz, and the 004291 sheet > the photo icon | Real photos of the straightened paper sheet (greyscale WebP). Each photo is of the sheet it belongs to: they are the flow-test sheets, and their answers are the ones stored. **No other sheet has a photo**; for those, the photo button is not shown. |
| A quiz coming up, no answer key | Home, Coming up | "Science Quiz 2", 3 days from the run date, 50 questions, red "No key". Grade 8 Narra and Acacia. |
| A draft | Home, Coming up (last, no date) | "Filipino Quiz 4": no date, not printed yet, no key, no classes. |
| Marked above the pass mark | Home > Marked > English Quiz 1 | Class average well above the pass mark of 70: shown in black. One student, on the list, has no sheet (see "absent"). |
| Marked below the pass mark | Home > Marked > Araling Panlipunan Quiz 2 | Grade 9 Yakal average well below the pass mark of 70: shown in red; most students are below pass. |
| Mixed True/False and A to D | Science Quiz 1 > Answer key | 10 True/False questions then 10 A to D, Grade 8 Sampaguita. |
| One quiz across three classes | Periodic Test 1 | Malunggay, Kamagong and Narra are all on it, each with scanned sheets (40 questions). |
| Different pass marks for one student | Grade 8 Malunggay > Ana Reyes (report card) | Reading Quiz 1, 2 and 3 have pass marks 60, 70 and 75. Ana got 14 of 20 (70%) on each: passed, passed, **below pass** on the third. |
| A late enrollee with an unclear-ID sheet | Periodic Test 1 > Results (Grade 8 Narra) | Jonah Bautista (004999) was added to Narra after the scan. A sheet whose ID could not be read is unmatched; picking Jonah matches it (the app suggests him). That sheet has no close-up. |
| An absent student | English Quiz 1 > Quiz page > Grade 8 Kamagong | 37 / 38 scanned. The one missing student is on the list and is counted as missing; nothing to check. |
| A 66-question A to E quiz | Reading Survey 66 | 66 questions, 5 choices each; Grade 8 Acacia, all scanned. |
| A 12-digit ID quiz | LRN Quiz | 12 ID digits on the sheet. Grade 9 Ipil students have 12-digit IDs (like a real LRN, but invented). All scanned and matched. |

## What is not in it

- Photos on any sheet other than those three: there are no matching photos, so those sheets have none rather than a wrong one.
- Handwritten name close-ups (unknown and late-enrollee sheets show "No photo of this part of the sheet").
- Close-ups of an unclear Student ID.
- Answer-key sheets scanned, ratings, matrix and multi-select questions.
