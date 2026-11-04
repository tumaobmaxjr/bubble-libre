# App design v3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply the user's later canvas edits (class colours, shorter icon-first screens, a new logo), make the backup an Excel file, seed sample data on the phone, then move to the new half-page answer sheet once it is proven on paper.

**Architecture:** Continues branch `tumaobmaxjr/design-v2` (PR #8). Phases A and B touch the app only. Phase C changes the sheet format in both the Python reference engine and the Dart port, and only ships after a real-paper corpus passes.

**Tech Stack:** as the v2 plan. `archive` may become a direct dependency for Task 3.

**Spec:** `docs/superpowers/specs/2026-11-04-app-design-v2/` (the HTML is the visual spec), `CHANGES-from-v2.md` beside it lists what changed. The AnswerKey canvas lost its rows by accident: the copy in the repo is the older full one, keep building from it, plus its stats and links as listed in CHANGES. ADR-0005, ADR-0006, ADR-0007 still bind.

## Global Constraints

Everything in `2026-11-04-app-design-v2.md` Global Constraints still holds, except: A4 is the default paper everywhere (the user's comment); the user's copy on the canvas replaces v2's wordier copy; the privacy line is the canvas's shorter one. Keep every behaviour earlier review fixes added even where a shorter screen no longer shows the old words: icons keep their full meaning in tooltips and screen-reader labels.

Student ID digits default to **6**, and the teacher can choose **4 to 12** per quiz.

## Review Focus

1. An old class with no colour shows a stable one, and upgrading keeps all data: Task 1.
2. A backup restored on another phone brings back everything, photos included: Task 3.
3. Editing a backup in Excel must not look like it will change the app: Task 3's Read me sheet says so, and the test proves edits are ignored.
4. A quiz with 12-digit IDs: scanning, matching, and the count limit all follow it: Task 1.
5. Sheet v2 never ships on synthetic results alone: Task 7's gate.

---

## Phase A: app

### Task 1: Class colours, New class, Student ID digits (Opus)

**Files:** `app/lib/data/db.dart` (+ `db.g.dart`), `app/lib/screens/new_class_screen.dart` (create), `app/lib/screens/class_lists_screen.dart`, `app/lib/widgets/class_dot.dart` (create), `app/lib/widgets/quiz_form.dart`, tests.

**Interfaces:** Produces `ClassLists.color` (`TextColumn`, nullable, `#RRGGBB`), `Color classColor(ClassList c)` (the stored colour, else a stable pick from the 10-colour palette by id), `ClassDot(ClassList c)`. Schema **v5**, in the same one-transaction upgrade.

Palette (from CHANGES): Moss #3E8E5E, Sky #3A7BD5, Clay #D0663B, Amber #C99A1E, Plum #8E57B5, Teal #1F8F8F, Rose #CC4F7A, Olive #7A8B2E, Navy #2E4A7A, Slate #6B7480. Spec `NewClass.dc.html`: Name, 10 swatches, Custom hex + hue slider, Preview, Import CSV / Type names, Create class. Classes' + opens it. Rename in the swipe also edits colour. The dot never carries meaning alone: the class name is always beside it.

New quiz and Edit quiz gain "Student ID digits" (stepper 4 to 12, default 6, locked once printed or scanned, like the layout), fed into `layoutSheet`'s existing `student_id_digits`, so the count limit follows it.

- [ ] Tests: `v4 upgrades to v5 with all data, colour null`; `a class with no colour keeps the same colour across restarts`; `an invalid hex cannot be saved`; `create a class with a custom colour`; `a 12-digit quiz lays out with 12 ID columns and its limit message updates`; `a printed quiz's digits cannot change`. Red, implement, green, commit.

### Task 2: Shorter screens (Sonnet)

Apply CHANGES-from-v2.md to Main, Quiz, QuizMenu, Scan, Results, Students, Classes, ItemAnalysis, Settings, AnswerKey header, using `ClassDot`. Copy exactly as the canvas. The Quiz page's print icon opens the existing print path until Phase C. Bands: `<50, 50s–60s, 70s ▲ pass, 80s, 90+` as drawn when the mark is 70; move the ▲ to the band holding the quiz's real mark. Keep: every old tooltip's meaning in `aria` form, 48 dp targets, 2x tests. Settings keeps "Moving to a new phone?" out, as the canvas removed it, but Restore stays. Goldens regenerated and looked at.

- [ ] Tests per changed copy and link; all existing behaviour tests pass with updated text. Commit per screen group.

### Task 3: Excel backup (Opus, then an Opus review)

**Files:** `app/lib/data/backup_xlsx.dart` (create), `app/lib/app_state.dart`, `app/lib/screens/settings_screen.dart`, tests.

One file, `bubblelibre-backup-YYYY-MM-DD.xlsx`: a valid workbook with sheets Read me, Classes, Students, Quizzes, Scores (one row per student per quiz: class, student, ID, quiz, date, score, max, percent, result), with IDs as text and no formulas. The whole database (from the existing `VACUUM INTO`) is stored inside as an extra package part, `bubblelibre/backup.sqlite`, declared in `[Content_Types].xml` and related from the package root. Restore accepts `.xlsx` (extracts that part, then the existing checks, confirm and swap) and old `.sqlite`. A workbook without the part is refused with "This Excel file isn't a BubbleLibre backup." Read me says: restoring brings back what was saved; edits made in the spreadsheet aren't restored.

- [ ] Tests: `the file opens with Python openpyxl and has the five sheets`; `LibreOffice headless converts it without error` (skip with a message if not installed); `IDs keep leading zeros`; `a name starting with = stays text`; `backup then restore brings back quizzes, sheets and photos`; `edits to the Scores sheet are ignored on restore`; `a plain Excel file is refused`; `a truncated file is refused and nothing changes`. Commit.
- [ ] Report the file size for the fixture and that real Microsoft Excel still needs a human check.

### Task 4: Logo A (Sonnet)

Logo option A "Bubble grid" from `Logo.dc.html`: four answer bubbles, one yellow. Replace the mark, launcher and iOS icons from Task 10 of the v2 plan, thicker small sizes because the canvas warns it's busy below 24 px. `BrandMark` follows. Commit.

## Phase B: experience it

### Task 5: Sample data (Sonnet)

**Files:** `app/tool/seed_sample.dart` (or a test-runner script), output `sample-backup.xlsx`, not committed. Uses the real `AppDb` and app code. Delivered as a backup file restored through Settings, so no sample code ships in the app.

Cases: 11 classes as on the canvas (some with custom colours), one with ñ and very long names; a quiz in progress (32 of 40, 3 to check); coming up with no key; a draft; marked quizzes above and below their pass mark; mixed T/F + A to D; one quiz across three classes; different pass marks (60, 70, 75) for one student; erased and double marks, each with crops; an unknown student; a late enrollee with an unclear-ID sheet; an absent student; a 66-question A to E quiz; a 12-digit ID quiz. Sheets with evidence photos taken from `app/test/fixtures/photos`, sized to stay under 30 MB in total.

- [ ] Test: `restoring the sample reaches Home with the in-progress card, and every case above exists`. Commit the tool, list the cases in `docs/` beside it.

## Phase C: sheet v2 (not started until Phases A and B are on the phone)

Spec: `AnswerSheet.dc.html`, rendered in `AnswerSheet.png`. Two half-page sheets on one page with a cut line, letters inside bubbles, row marks, From your teacher note, marking examples.

### Task 6: Engine and layout (Opus)

Corners stay ArUco markers, drawn like the canvas's squares at scan size (they carry the template id: ADR-0001). A new template format stores the half-page size; a photo of one cut half reads like a page. An uncut photo shows two sets of the same markers: refuse it with "Cut the sheet in half first", or read the top half if that proves safe. Old quizzes keep their stored layout. Letters inside bubbles change what "empty" looks like, so measure the classifier on synthetic photos first (`--realism hard`). If silent errors appear, try lighter letters; if they stay, the letters move out of the bubbles and the user decides. New quiz gets "From your teacher" text and half-page or full-page; a count over a half page's limit uses a full page. Python and Dart stay at parity, with fixtures.

### Task 7: Real-paper gate (the user prints and films, then Opus evaluates)

Regenerate the kit with `bubblelibre kit`; the user prints and films it as in ADR-0007. The bar is **0 silent errors**, and the read rate is reported. Sheet v2 stays off for new quizzes until this passes.
