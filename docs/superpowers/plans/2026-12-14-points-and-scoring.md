# Points and the Ways to Score Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Teachers set points per section and per item, accept extra letters, throw an item out ("Everyone"), and pick
how select-all items score.

**Architecture:**
- **Grading:** new rules go into the twin graders, `grade.dart` and `grade.py`, kept equal by the parity fixtures.
- **Section defaults:** they live on the quiz spec's sections. `keyOf(quiz)` merges them into each key item, so every
  grading caller sees the final points and rule without change.
- **Item overrides:** the key stores only what differs from the section. The key screen keeps those values on save
  and edits them in an item sheet.

**Tech Stack:** Flutter, Riverpod, drift; Python reference engine.

**Spec:** `docs/superpowers/specs/2026-12-14-points-and-scoring-design.md`

## Global Constraints

- **Never change the printed sheet:** a points or rule change must not change the printed sheet or the template ID, and
  must not ask for a reprint.
- **Same score on phone and engine:** phone and Python give the same score for every case (`test/data/grade_parity_test.dart`).
- **Rule ids:**
  - `any_of`, `everyone`, `partial_right`, `partial_letters`;
  - the existing `exact`, `partial`, `tolerance`, `per_position` and `record_only`.
- **Points:** 0.5 steps, 0.5 to 100, default 1.
- **Copy, word for word:**
  - "Points each", "How to score", "Also accept", "Everyone gets the point", "Reset to section";
  - choices "All or nothing", "Count each right answer", "Right answers minus wrong ones", "Each letter right or wrong";
  - warning "Shading every letter gets full points.";
  - tags "2 pts", "A or C", "Everyone", "Partial".
- **Environment:**
  - Flutter env: `export PATH=$HOME/development/flutter/bin:$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=$HOME/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`, run from `app/`.
  - Run one flutter process at a time.
  - The openpyxl tests need `BL_PYTHON` set to a Python that has openpyxl.

## Review Focus

1. **Key saved before this change, with no points or scoring:** it grades exactly as before (1 point, `exact`).
2. **Old quiz with no spec** (`specOf` is null): `keyOf` leaves the key as is, with no crash.
3. **`everyone` on a flagged item:** the score is not held for review. On a blank sheet, it still counts toward the max.
4. **Choose-one key answer edited after "Also accept" was set:**
   - the extra letters stay;
   - the new main answer is always in the list;
   - picking the main answer as an extra is impossible.
5. **Edit quiz changes only points on a quiz with sheets:**
   - re-score prompt, no layout or reprint warning;
   - the template ID is unchanged.

---

### Task 1: The new rules in both graders

**Files:**
- Modify: `app/lib/data/grade.dart`, `engine/bubblelibre/grade.py`, `engine/tools/export_grade_fixtures.py`
- Regenerate: `app/test/fixtures/grade.json`
- Test: `engine/tests/test_engine.py::test_scoring_rules` (extend), `app/test/data/grade_parity_test.dart` (unchanged, reads fixtures)

**Interfaces:**
- **Produces:** `scoringRules` / `SCORING_RULES` include the four new ids.
- **Key item shapes:**
  - `any_of`: `{answer: ['A','C'], scoring:'any_of'}`;
  - `everyone`: `{scoring:'everyone'}`, and `answer` is optional;
  - `partial_letters`: `{answer:[...], scoring:'partial_letters', options:4}`.

- [ ] **Step 1: Add score cases to `SCORE_CASES` in the exporter and to `test_scoring_rules`**
  Each line is (response, key) → expected:
  - `"C"`, any_of [A,C] → 1; `"B"`, any_of [A,C] → 0; `None`, any_of → 0
  - `None`, everyone → 1; `"B"`, everyone → 1; `["A","B"]`, everyone → 1
  - [A,C], partial_right [A,B] → 0.5; [A,B,C,D], partial_right [A,B] → 1; None → 0
  - [A,C], partial_letters [A,B] options 4 → 0.5; [A] → 0.75; [A,B,C,D] → 0.5; `[]` → 0; None → 0
- [ ] **Step 2: Add grade cases**
  - everyone, flagged: `{q1: None}`, key q1 everyone points 2, flagged {q1} → score 2, max 2, status `ok`.
  - A 2-point any_of: `{q1:'C'}` → score 2.
- [ ] **Step 3: Run the Python test to see it fail.** Run `cd engine && python -m pytest tests/test_engine.py -k scoring -q`.
  Expected: FAIL (unknown rule).
- [ ] **Step 4: Implement in `grade.py`, then mirror in `grade.dart`.**
  - In `grade()`, a flag on an `everyone` item does not set `unchecked`.
  - `partial_letters` uses `options` from the key item.
- [ ] **Step 5: Regenerate fixtures and run both sides.**
  - `cd engine && python tools/export_grade_fixtures.py`
  - `cd app && flutter test test/data/grade_parity_test.dart test/data/grade_test.dart`
  - Expected: all pass.
- [ ] **Step 6: Commit** `feat(grade): any_of, everyone, partial_right, partial_letters in both graders`

### Task 2: Section defaults reach every grade

**Files:**
- Modify: `app/lib/data/quiz_data.dart` (`keyOf`, `typedScoreStep`), `app/lib/data/stats.dart` (`keyAnswer` and item findings)
- Create: nothing new. Put the helper `sectionOfQuestion` in `quiz_data.dart`, beside `specOf`.
- Test: `app/test/data/quiz_data_test.dart`, `app/test/data/stats_test.dart` (extend whichever holds `typedScoreStep` / item-analysis tests)

**Interfaces:**
- **Produces:**
  - `Map<String, dynamic>? keyOf(Quiz quiz)`: same signature. Every item without its own `points` or `scoring` gets
    them from its section. A `multi_select` section with `scoring: partial_letters` also gets `options` (the
    section's column count).
  - `int? sectionOfQuestion(Map<String, dynamic> spec, String qid)`: the index of the section holding `qid`. It uses
    layout's numbering: sections in order, numbers counting from 1, a `count` per splittable section and 1 for the
    others. Read `_sectionBlock` in `app/lib/sheet/layout.dart` for the ids of matrix and ranking sections.
- **Consumes:** Task 1 rule ids.

- [ ] **Step 1: Failing tests**
  - Spec sections `[{type:'options',options:4,count:2,points:2},{type:'multi_select',options:4,count:1,scoring:'partial_letters'}]`, key `{q1:{answer:'A'}, q2:{answer:'B',points:3}, q3:{answer:['A','B']}}`:
    - `keyOf` gives q1 points 2, q2 points 3, and q3 `scoring` `partial_letters`, `options` 4, points 1;
    - `maxScoreOf` = 6.
  - A quiz whose templateJson has no `spec`: `keyOf` returns the stored key unchanged.
  - `typedScoreStep` with any of `partial_right`/`partial_letters` → 0.01.
  - Item analysis:
    - an `everyone` item gives a finding whose answer reads `Everyone`;
    - an `any_of` [A,C] item counts sheets with A or C as right.
- [ ] **Step 2: Run the tests to see them fail.** `flutter test test/data/quiz_data_test.dart test/data/stats_test.dart`
- [ ] **Step 3: Implement `sectionOfQuestion` and the merge in `keyOf`; widen `typedScoreStep`; teach `keyAnswer` and the right/wrong count about `any_of` and `everyone`.**
- [ ] **Step 4: Run the tests to see them pass**, plus `test/data/grade_parity_test.dart`.
- [ ] **Step 5: Commit** `feat(app): section points and scoring reach every grade through keyOf`

### Task 3: The key screen keeps and edits item settings

**Files:**
- Modify: `app/lib/screens/key_screen.dart` (`_saveKey` at about line 146, the item rows, and the long-press or "⋯" handling)
- Create: `app/lib/widgets/item_scoring_sheet.dart`, the bottom sheet from the spec
- Test: `app/test/screens/key_screen_test.dart`, `app/test/widgets/item_scoring_sheet_test.dart`, plus goldens `key_item_tags.png` and `item_scoring_sheet.png` (+`_dark`)

**Interfaces:**
- **Consumes:** `keyOf`, `specOf`, `sectionOfQuestion` (Task 2).
- **Produces:**
  - `Future<ItemScoring?> showItemScoringSheet(BuildContext, {required Question q, required ItemScoring current, required ItemScoring section})`
  - `typedef ItemScoring = ({double points, String scoring, List<String> alsoAccept})`.
  - The key stores only fields that differ from `section`. With `alsoAccept` set, the item is
    `{answer:[main,...extra], scoring:'any_of'}`.

- [ ] **Step 1: Failing tests**
  - **Save keeps settings:** a key with `q1:{answer:'A',points:2,scoring:'everyone'}`; change q2's answer and save; q1
    is unchanged in the saved JSON.
  - **Item sheet:**
    - choose-one shows Also accept and no How to score;
    - select-all shows How to score with the four choices, and "Count each right answer" shows "Shading every letter gets full points.";
    - true/false shows neither;
    - the main answer's letter is not selectable under Also accept.
  - **Row tags:** for points 2 the row shows "2 pts"; for any_of A,C "A or C"; for everyone "Everyone"; a select-all
    item with a partial rule different from its section shows "Partial"; equal to the section shows no tag.
  - **Reset:** "Reset to section" removes the item's own `points`.
  - **Answer change:** changing the main answer of an any_of item keeps the extras and drops the new main answer from them.
- [ ] **Step 2: Run the tests to see them fail.**
- [ ] **Step 3: Implement.**
  - The row opens the sheet on long-press, and on a trailing "⋯" icon button with tooltip "Scoring for item N".
  - The stepper goes in 0.5 steps from 0.5 to 100.
  - Saving a changed setting goes through the existing re-score sheet when sheets exist.
- [ ] **Step 4: Run the tests and goldens** (`--update-goldens` for the two new goldens only). Look at the PNGs.
- [ ] **Step 5: Commit** `feat(app): item sheet on the answer key: points, Also accept, Everyone, How to score`

### Task 4: Section settings in New and Edit quiz

**Files:**
- Modify:
  - `app/lib/widgets/quiz_form.dart`: More options holds "Points each", plus "How to score" when the single section is `multi_select`;
  - `app/lib/screens/sections_editor_screen.dart`: "Points each" on each section card;
  - `app/lib/screens/edit_quiz_screen.dart`: lines 79 and 274;
  - `app/lib/screens/new_quiz_screen.dart`: line 92.
- Test: `app/test/widgets/quiz_form_test.dart`, `app/test/screens/edit_quiz_screen_test.dart`, `app/test/screens/sections_editor_test.dart` (the existing names; extend them), plus the goldens these touch.

**Interfaces:**
- **Produces:** sections carry `points` (omitted when 1) and `scoring` (omitted when `exact`).
- **Produces:** `bool sameLayout(List<Map<String, dynamic>> a, List<Map<String, dynamic>> b)` in `quiz_form.dart`.
  It is `sameSections` with `points` and `scoring` ignored. Use it wherever the question is "do the printed sheets
  change": edit_quiz 79 and 274, new_quiz 92. `sameSections` stays the test for "anything changed".

- [ ] **Step 1: Failing tests**
  - **More options:** setting Points each to 2 saves `sections[0].points == 2`.
  - **Select-all quiz:** "How to score" set to "Each letter right or wrong" saves `scoring: 'partial_letters'`.
  - **Sections editor:** card 2's Points each at 1.5 saves `points: 1.5`.
  - **Edit quiz with sheets, only points changed:**
    - the save sheet offers re-score and no reprint or new-questions row;
    - after saving, `quiz.id` is unchanged and `maxScoreOf(keyOf(quiz))` reflects the new points.
- [ ] **Step 2: Run the tests to see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests to see them pass.** Then update the goldens that changed and look at each.
- [ ] **Step 5: Commit** `feat(app): Points each and How to score on sections, a re-score not a reprint`

### Task 5: Docs, changelog, full gate

**Files:**
- Modify: `docs/adr/0004-bubble-groups-and-read-rules.md` (addendum: the four rules and that section defaults resolve in `keyOf`), `GLOSSARY.md` ("Points", "Accepted answers", "How to score"), `CHANGELOG.md` (`## Unreleased`, Added: points per section and item, Also accept, Everyone gets the point, four ways to score select-all)

- [ ] **Step 1: Write the docs.**
- [ ] **Step 2: Full gate.**
  - `flutter analyze`: expect "No issues found!".
  - `BL_PYTHON=<venv with openpyxl> flutter test -r failures-only`: expect "All tests passed".
  - `cd engine && python -m pytest -q`: expect all to pass.
- [ ] **Step 3: Commit** `docs: points and ways to score in ADR-0004, GLOSSARY, CHANGELOG`
- [ ] **Step 4: Whole-branch review** by one fresh Claude reviewer. Then a phone build (`--build-number=$(tool/version_code.sh)`) for the owner's check.
