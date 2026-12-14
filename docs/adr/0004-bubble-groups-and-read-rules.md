# ADR-0004: Every question is a bubble group with a read rule

**Status:** Accepted · **Date:** 2026-11-03

## Context

The brief lists eleven answer types (3/4/5/6+ options, True/False, multiple select, numerical,
matrix, ranking, ordinal scale, fill-in codes). Writing eleven separate readers would multiply
code and bugs.

## Decision

Every question is a **bubble group** (a grid of bubbles, rows × columns) plus a **read rule**
that turns the marks into a response. There are four read rules:

| Read rule | Answer types | Response |
|---|---|---|
| `single` (one per row) | 3, 4, 5, 6+ options, True/False, ordinal scale, each matrix row | one option or blank |
| `multi` (any per row) | multiple select | a set of options |
| `digit_columns` (one per column) | numerical, fill-in codes, student ID | a string of digits/characters |
| `ranking` (one per row and per column) | ranking | an ordering |

Answer types are template-level presets that expand to a bubble group and a read rule.
Scoring is a separate step that compares a response with the answer key:
exact match, partial credit (multi), numeric tolerance (numerical), per-position credit (ranking),
or "record only" (surveys, matrix, ordinal scale).

## Consequences

- The engine only knows four read rules. New answer types are usually just new presets.
- Violations of a read rule (two marks in a `single` row, a repeated rank) become flags, not
  guesses (ADR-0005).

## Addendum 2026-12-14: points and four more scoring rules

Teachers set points per section and per item, and choose how a select-all item scores
(spec `docs/superpowers/specs/2026-12-14-points-and-scoring-design.md`). Four rules join the grader, in
`grade.py` and `grade.dart` together, held equal by the parity fixtures:

- `any_of`: the answer is a list of letters; a response equal to any one of them scores full.
- `everyone`: full points for every response, blank included; a flag on it never holds the score.
- `partial_right`: right letters shaded ÷ right answers; a wrong letter costs nothing.
- `partial_letters`: each of the item's `options` letters is judged (right shaded, or wrong left blank) and the
  fraction judged right is earned; a blank response earns 0.

Section defaults (`points`, and `scoring` for select-all) live in the quiz spec. The key stores only what an item
sets apart from its section, and `keyOf(quiz)` merges the two, so every grade reads final values. Points and rules
are not layout: changing them re-scores and never changes the printed sheet or its template ID.
