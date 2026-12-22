# Glossary

Domain vocabulary for BubbleLibre. Use these terms in code, issues, docs and UI copy.
"Avoid" lists synonyms that should not be used for the same concept.

## Sheets and templates

**Template**
: A versioned JSON document that describes one kind of sheet: page size, markers, blocks,
questions, and the position of every bubble in template space. See ADR-0001. Format 1 is a
full page; format 2 adds how the cut sheet is printed (sheets per page) and whether bubbles carry
letters. See ADR-0009.
_Avoid:_ form, layout, design.

**Sheet**
: One printed page generated from a template, as handed to a student.
_Avoid:_ form, paper, page (when the printed object is meant).

**Sheets per page**
: How many copies of a sheet are printed on one A4 page: 1 (full page), 2 (cut in half) or 4
(cut in 4). Stored as `per_page` in the quiz spec and in a format-2 template's `print`. See ADR-0009.
_Avoid:_ multi-up (fine in prose), n-up, copies.

**Cut sheet**
: One sheet cut from a page printed with 2 or 4 sheets per page, with its own four markers. In a
format-2 template, the page is the cut sheet. A photo showing more than one copy is an uncut page
and is refused ("Cut the sheet in half first").
_Avoid:_ half, slip, ticket.

**Template space**
: The coordinate system of a template, in millimetres from the top-left corner of the page.
After alignment, a scan is in template space.

**Marker**
: One of the four ArUco squares printed at the corners of every sheet. Markers locate the sheet
in a photo and encode the template ID.
_Avoid:_ anchor, corner mark, fiducial (fine in prose, but use "marker" in code).

**Template ID**
: The number that identifies a template (0–62,499), encoded across the marker pairs. A new quiz gets a random one, never used before and sharing no high or low value with another quiz on the phone. See ADR-0001.

**Quiz spec**
: The short JSON a teacher's choices produce: name, paper size, student ID length and a list of
sections. `layout_sheet` turns it into a template.

**Section**
: One entry of a quiz spec: an answer type and how many questions, such as "20 questions, A–D".
The layout may split a section into several blocks across columns.
A full-page quiz that does not fit below the Student ID block is laid out **beside the ID**: columns clear of the
ID block start at the half page's top, so up to 100 A to D questions fit on A4 (ADR-0009 addendum).

**Name field**
: The "Name:" line on a sheet (every sheet made by `layout` has one). The engine never reads it as text; the app crops it as a photo.

**Block**
: A group of consecutive questions on a sheet that share an answer type and layout, such as
"questions 1–20, 4 options".

**Question**
: One item the student answers. It has an answer type, a bubble group and a read rule.

**Answer type**
: A template-level preset for a question: `options` (3, 4, 5, 6+), `true_false`, `multi_select`,
`numerical`, `matrix`, `ranking`, `ordinal_scale`, `code`. Each expands to a bubble group and a
read rule. See ADR-0004.
_Avoid:_ question type (in code).

**Bubble**
: One printed circle a student can fill.
_Avoid:_ circle, cell, option (an option is the label; a bubble is the printed circle).

**Option**
: The label a bubble stands for, such as `A`, `True`, `3` or `7`.

**Bubble group**
: The rows × columns grid of bubbles belonging to one question.

**Read rule**
: How marks in a bubble group become a response: `single`, `multi`, `digit_columns`, `ranking`.
See ADR-0004.

**Code field**
: A question with answer type `code` and read rule `digit_columns`, used for student IDs or
subject codes.

## Scanning

**Scan**
: One photo of one sheet, together with everything the engine derived from it.
_Avoid:_ image, capture (as a noun).

**Capture**
: The act of taking the photo, including auto-capture when markers are found and the image is
sharp.

**Alignment**
: Mapping a photo into template space using the markers (a homography).
_Avoid:_ dewarp, rectify (in code).

**Fill score**
: A number in [0, 1] for one bubble: how dark its interior is relative to the surrounding paper.

**Mark**
: A bubble the engine classifies as filled.

**Response**
: What a student answered for one question, produced by applying the read rule to the marks:
an option, a set of options, a string of digits, an ordering, or blank.
_Avoid:_ answer (ambiguous with the answer key).

**Flag**
: A response the engine is not sure about, with a reason: `ambiguous`, `multiple`, `blank`,
`erased`, `invalid_rank`, `low_contrast` (glare or overexposure washed out that
area), `faded` (left blank on a sheet whose printed black came out light, from a photocopy, dim light or
overexposure, so a light mark may be lost; never forces a retake), `circled` (the middle of a bubble is paper but the band
inside its outline, or a loop round the outside of it, is dark: circled, or shaded around a white middle), `stroke` (an X,
a check or a line through a bubble, not shading: never read as a mark on its own, as an X may mean "not this one"). The
teacher confirms or corrects it. See ADR-0005.
_Avoid:_ warning, error.

**Outline contrast**
: How dark a question's printed bubble outlines are compared with the sheet's typical outline.
A local reference used to compensate for glare. See ADR-0005.

**Silent error**
: A response that is wrong and was *not* flagged. The most important accuracy metric.

## Grading

**Exam**
: A set of sheets graded together: one template, one or more answer keys, and the resulting
scans and results.
_Avoid:_ test (reserved for software tests), quiz, assessment (in code).

**Answer key**
: The correct response and scoring rule for each question of a template.

**Key sheet**
: The quiz's answer sheet with "KEY SHEET" where the name and Student ID go, for the teacher to shade as the answer key.
The bubbles are where the answer sheet has them. The engine knows it by the solid square on the Name line and the missing
Student ID outlines; it is never saved as a student's sheet. An answer sheet can be scanned as the key too.

**Set**
: One of up to four versions of a quiz's test paper, Set A to D, given to students side by side. The sets share the questions'
number, choices and points; each has its own answer key and its own number on the corner squares, so a scan knows the set.
Set A is the quiz itself (ADR-0011).

**Scoring rule**
: How a response earns points: `exact`, `partial`, `tolerance`, `per_position`, `record_only`, and since 1.1
`any_of`, `everyone`, `partial_right`, `partial_letters` (ADR-0004 addendum).

**Points**
: What a question is worth. A section sets "Points each" (default 1, in 0.5 steps to 100); one item may override it
on the answer key. Stored on the item only when it differs from its section.

**Accepted answers**
: Two or more letters picked on a choose-one item's key: any one of them earns full points (`any_of`), and the student
shades one. Not a select-all item, where the student shades every right letter. "Everyone gets the point" (`everyone`) throws an item out: every sheet earns it,
blank or flagged.

**How to score**
: The rule a select-all item uses, set on its section and overridable per item: All or nothing (`exact`), Count each
right answer (`partial_right`), Right answers minus wrong ones (`partial`), Each letter right or wrong
(`partial_letters`).

**Result**
: The confirmed responses and score of one student for one exam.

**Roster**
: Shown to teachers as "class list". The list of students for an exam, matched to scans through the student ID code field.

## Quality

**Corpus**
: The labelled collection of real photos of filled sheets used to measure accuracy.
See ADR-0007.

**Label**
: The ground-truth marks for one corpus photo.

**Reference engine**
: The Python implementation of the engine in `engine/`, which defines correct behaviour.
See ADR-0002.

## Saving

**Backup file**
: One `.xlsx` workbook holding the whole database (classes, quizzes, keys, sheets with their photos) plus readable
tabs. Restore reads it back. Made by Share a backup file, or saved by itself into a place as
`BubbleLibre backup <date>.xlsx`.
_Avoid:_ export (an export cannot be restored), dump.

**Place**
: A folder the app saves into by itself: **on this phone** or **in the cloud** (a folder of a cloud app such as
Google Drive). A teacher may set either, both or none. Prefs are per place (`phone_…`, `cloud_…`). See ADR-0010.
_Avoid:_ location, destination, sync target.

**Save your data**
: The Settings section where places are picked; the app then keeps a gradebook and backups there. One way only:
nothing in the folder comes back to the app.
_Avoid:_ sync (it implies two ways).

**Your-edits copy**
: A `Gradebook.xlsx` in a place that the app did not write (a teacher edited it, or it was there before),
kept as `Gradebook (your edits, <date>).xlsx` before the app writes its own. The app never overwrites a gradebook it did not write.
