# Simple Quiz Form Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** New and Edit quiz with sections, classes and a small preview directly on the form, plus a progress bar teachers see.

**Architecture:** `SectionsEditorScreen` becomes the `SectionCards` widget on the form; classes become chips on the form; Quiz settings keeps only the rare fields. `SheetPreview` becomes a thumbnail that opens a shared `ZoomScreen`. `withProgress` shows at once and for at least 500 ms.

**Tech Stack:** Flutter, Riverpod, Drift, `printing`.

**Spec:** docs/superpowers/specs/2026-12-16-simple-quiz-form-design.md

## Global Constraints

- Tap targets 48; large text; dark theme; reduced motion; screen-reader labels.
- Kept old section types are shown, never changed. No new dependency, no new permission.
- Run one flutter process at a time. Branch `quick-quiz`. No push or merge without the owner.

## Review Focus

- A section count left blank or 0 while typing: the error shows at the sections and the form does not save.
- Going 1 → 2 → 1 sections: the Questions pills show the count of the section left, not the old one.
- A class made with + from the form: it is picked when the teacher comes back, even when it would be hidden.
- A class that has scanned sheets (Edit quiz): its chip cannot be dropped.
- ID digits lowered in Quiz settings below a class's IDs: the reason is seen there, not only under the sheet.
- The print dialog returning false on a quiz printed before: no question, still locked.

### Task 1: A progress bar that is seen

**Files:** `lib/widgets/progress.dart`, `lib/screens/new_class_screen.dart`, `lib/screens/class_list_screen.dart`; tests `test/widgets/progress_test.dart`, `progress_wiring_test.dart`, `test/screens/harness.dart`.

**Produces:** `const progressMinimum = Duration(milliseconds: 500)` (replaces `progressDelay`); `class ProgressBar` (replaces `TopProgressBar`), 6 high, in a centred card with the label.

- [ ] Tests first: "shows on the first frame", "quick work keeps it 500 ms", "a throw closes it at once"; wiring gains `new_class_screen.dart` 'Saving the class…' and `class_list_screen.dart` 'Adding students…'.
- [ ] Run: fail. Implement. `settle()` in the harness waits while a `ProgressBar` is up. `importStudents` drops its own dialog and `_bigList`.
- [ ] Run the progress, class, backup, settings and gradebook tests: pass. Commit.

### Task 2: A cancelled first print can unlock the quiz

**Files:** `lib/screens/quiz_screen.dart` (`printQuiz`), `lib/data/db.dart`; test `test/screens/quiz_screen_test.dart`.

**Produces:** `Future<void> AppDb.unmarkPrinted(int id)`; `printQuiz(..., {required NavigatorState navigator})`.

- [ ] Tests first: printer returns false on a first print → dialog "Did any sheets print?"; No → `printedAt` null; Yes → kept; dismissed → kept; a print error → no question, kept; printed before → no question, kept; `true` → no question.
- [ ] Run: fail. Implement (lock stays before the dialog). Run: pass. Commit.

### Task 3: Small preview, tap to enlarge

**Files:** `lib/widgets/sheet_preview.dart`, create `lib/widgets/zoom_screen.dart`, `lib/screens/student_sheet_screen.dart` (uses it), `lib/app_state.dart`; tests `test/widgets/sheet_preview_test.dart`, harness fakes.

**Produces:** `ZoomScreen({required String title, required Widget image})`; `sheetRasterProvider` of type `Future<Uint8List> Function(Uint8List pdf, {double dpi})`, default 96, 220 when enlarged.

- [ ] Tests first: the thumbnail is at most 110 wide; tap opens `ZoomScreen` and asks for dpi 220; a failed preview does not open; semantics is a button "Preview of the sheet … Tap to enlarge".
- [ ] Run: fail. Implement. Run: pass. Commit.

### Task 4: Sections on the form

**Files:** `git mv lib/screens/sections_editor_screen.dart lib/widgets/section_cards.dart`; `lib/widgets/quiz_form.dart`; callers drop `heading`; tests `sections_editor_screen_test.dart` → `section_cards_test.dart`, new/edit quiz, fewer_words, large_text.

**Produces:** `SectionCards({required List<Map<String,dynamic>> sections, required ValueChanged<List<Map<String,dynamic>>> onChanged})`; `AddSectionButton({required VoidCallback onPressed})`; `Map<String,dynamic> newSection()` → `{'type':'options','options':4,'count':10}`.

- [ ] Tests first: on New quiz one tap on "Add section" gives two cards and a total of 30; Remove → the pills show the remaining count; blank count blocks with its reason; T/F, A to C, A to D, A to E all offered; kept types unchanged; points per section saved.
- [ ] One section: the card holds the existing Choices pills and Questions pills (20/50/100/Custom stay one tap). Two or more: the stepper cards.
- [ ] Run: pass. Commit.

### Task 5: Classes on the form, Quiz settings trimmed

**Files:** `lib/widgets/quiz_form.dart`, `test/screens/*`.

- [ ] Tests first: one tap on a class chip picks it and another drops it; a class with sheets cannot be dropped; more than shown → "All N classes"; + opens New class and the class made is picked on return; the problem text sits under the chips; digits lowered in the sheet show the reason there; the card reads "Pass 70% · Key: type it in".
- [ ] Run: fail. Implement. `problems()` points classes at a new `_classesKey`. Run: pass. Commit.

### Task 6: Finish

- [ ] Goldens regenerated and looked at; GLOSSARY/CHANGELOG; `flutter analyze`; full suite with `BL_PYTHON`.
- [ ] One fresh reviewer on the whole change, one fix pass, phone build.
