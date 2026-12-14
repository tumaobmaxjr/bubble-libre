# Points and the ways to score (Step 2)

Owner-approved 2026-12-14. Ships as `1.1.0-beta.1`.

## Why

Teachers give different weights to parts of a test (Part I 1 point each, Part II 2 points each), throw out a bad item,
accept two letters for an ambiguous item, and score "select all" items in the way their school does. The grading code
already knows `points` and `partial`, but no screen sets them, and saving the answer key keeps only `answer`, wiping
any points or rule.

## Goals

1. **Points per section**, set in New and Edit quiz, under the section's More options: "Points each" (default 1).
2. **Points per item**, overriding its section, set on the Answer key.
3. **Also accept** (choose-one items only): more letters that also earn full points ("A or C").
4. **Everyone gets the point** (any scored item): full points for every sheet, blank or flagged, and the item never
   needs checking.
5. **How to score** a select-all item. A section default in More options, overridable per item. The teacher picks
   (owner, 2026-12-14: "nakadepende na lang sa teacher"):

   | Choice | Rule id | Fraction of the points | A,B right; A,C shaded | All shaded |
   |---|---|---|---|---|
   | All or nothing (default) | `exact` | 1 if exactly the right set | 0 | 0 |
   | Count each right answer | `partial_right` | right shaded ÷ right answers | 0.5 | 1 |
   | Right answers minus wrong ones | `partial` (exists) | max(0, (right − wrong shaded) ÷ right answers) | 0 | 0 |
   | Each letter right or wrong | `partial_letters` | letters judged right ÷ letters on the item; blank = 0 | 0.5 | 0.5 |

   "Count each right answer" shows under the choice: "Shading every letter gets full points."
   A letter is judged right when it is a right answer and shaded, or a wrong one and left blank.

## Non-goals

- New rules for Number, Ranking, True or false, Matrix or Scale items (True or false has no "Also accept").
- Sets (Step 3).
- Negative points or penalties beyond the select-all choices.

## Anti-goals

- Changing points or a rule must never change the printed sheet, its template ID, or ask for a reprint.
- A sheet's score must never differ between the phone and the Python engine (grade parity).
- Saving the key must never drop a points value or rule set on an item.

## The data

- **Section defaults** live in the quiz spec (`templateJson['spec']['sections'][i]`): `points` (number, default 1)
  and, for `multi_select` sections, `scoring` (default `exact`). Layout ignores both.
- **Item settings** live in the key, as today: `questions[qid] = {answer, scoring?, points?}`. An item stores
  `points` or `scoring` only when it overrides its section.
- **New rules** in `grade.dart` and `grade.py` together, with parity fixtures:
  - `any_of`: answer is a list of letters; a response equal to any one of them scores 1.
  - `everyone`: scores 1 for any response, null included; a flag on it does not hold the score.
  - `partial_right` and `partial_letters` as in the table. `partial_letters` needs the item's letter count:
    the key item stores `options` (the column count) when this rule applies.
  - Add all to `scoringRules` / `SCORING_RULES`.
- **One place resolves the defaults:** `keyOf(quiz)` returns the key with each item's effective `points` and
  `scoring` filled in from its section, so every caller (`gradeOf`, Results, gradebook, report, tries, Excel, typed
  score, item analysis) sees the final values. Items map to sections by the numbering layout uses (sections in
  order, numbers counting up).

## Screens

- **New / Edit quiz, section More options:** "Points each" stepper (0.5 steps, 0.5 to 100). For a select-all section
  also "How to score" with the four choices. A change on a quiz with scanned sheets goes through the existing "Save
  and re-score" sheet; it is not a layout change.
- **Answer key:** long-press a row, or tap its "⋯", to open the item sheet:

  ```
   Item 12                          ✕
   Points          [ − ]  2  [ + ]
   Also accept     ( A ) ( B ) [C] ( D )     choose-one only
   How to score    Each letter right or wrong ▾   select-all only
   ☐ Everyone gets the point
  ```

  The row shows a small tag when it differs from its section: "2 pts", "A or C", "Everyone", "Partial".
  Points default to the section's; "Reset to section" appears when overridden.
- **Elsewhere:** totals follow from `maxScore`. Item analysis marks an `everyone` item "Everyone" and counts any
  accepted letter as right. `typedScoreStep` returns 0.01 for any partial rule and treats `everyone` and `any_of` by
  their points.

## Decided by Claude (owner may change)

- Points in 0.5 steps, 0.5 to 100.
- Section-level "How to score" plus per-item override, so ten select-all items need one choice, not ten.
- Defaults resolved in `keyOf`, not stored on every item, so a section change re-scores without rewriting keys.

## Testing

- Grade unit and parity cases for each new rule: blank, flagged, unanswered, all shaded.
- Saving the key keeps `points` and `scoring`.
- A 2-point section gives a max of 2 × n; an item override wins over its section.
- Changing section points re-scores and does not change the template ID.
- Goldens: the key screen with tags, the item sheet, section More options.

## Docs

ADR-0004 addendum for the new rules; GLOSSARY "Points", "Accepted answers", "How to score". Website issue only when
this reaches `main`.

## Revision 2026-12-15 (owner, after trying it on the phone)

The item sheet was too much. Simpler answer key:

- **Letters toggle.** Tap a letter to pick it, tap it again to drop it. On a choose-one item, two or more picked
  letters mean any of them is right (`any_of`); every picked letter is highlighted. No separate "Also accept".
- **Points under the letters:** "− 1 pt +" on every row, starting at the section's points.
- **No answer = everyone gets the point.** No "Everyone gets the point" checkbox: a scored item left blank is saved
  as `everyone`. The row says "No answer · everyone gets the point" (highlighted); the header counts "N with no
  answer". Save key stays enabled; when any item has no answer, a confirm asks first: "Q1 and Q5 have no answer.
  Everyone gets the point for them." with Go back / Save.
- **⋯ only on select-all items**, for How to score. Flagged marks from a scanned key still need "? tap to fix".
