# ADR-0011: Sets share the quiz's layout

**Status:** Accepted · **Date:** 2026-12-18 · **Builds on:** ADR-0001, ADR-0004

## Context

Teachers give Set A and Set B to students side by side. Each set needs its own answer key, and the app must know which set
a sheet is without asking: a student who forgets to shade a set bubble would be scored wrongly.

## Decision

- A set is the quiz's own layout under **another template id**, so the corner squares name it. Nothing is shaded or picked.
- Set A is the quiz itself. Set B to D are rows of `QuizSets` (id, quiz, letter, key). The template is stored once, on the quiz.
- A sheet keeps its set (`Sheets.setLetter`). Its grade always comes from that set's key, through `QuizKeys`. A set with no
  key has no score; Set A's key never stands in.
- Ids come from the same pool as quizzes' and share no marker value, so half of one set over half of another is refused.
- Questions are not matched across sets: Hard questions is per set. The app does not shuffle; teachers write their papers first.

## Consequences

- A quiz of four sets uses four of the about 250 marker values that keep mixed sheets apart (see `_templateIdChoices`).
- Anything that grades a sheet must ask `QuizKeys`, never `quiz.keyJson`.
- A change to the layout changes every set, and clears every key.
