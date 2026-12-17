# A "Select all that apply" section

Approved by the owner on 2026-12-17. Small change: this is the spec and the plan. The sheet, the reader, the answer key
and the scoring know select-all already; no screen made one.

1. Each section of New and Edit quiz has a switch, **Select all that apply**, with "Students shade every right letter."
   under it. Off by default. Also on a quiz with one section, under its number of questions.
2. On, the section is `multi_select` with the same choices, count and points, and **How to score** shows below: the four
   ways of 2026-12-14, All or nothing first. Off again, the section is choose-one and its way to score goes.
3. T / F has no switch: one answer. Picking T / F turns select-all off.
4. After printing, the switch changes the printed sheet, so it saves as a new copy, as changing the choices does. How to
   score alone re-scores.
5. "A to D" becomes "Select all, A to D" where a quiz or a change is described.
6. How to score explains itself (owner, after trying it on the phone, 2026-12-17). Tapping it opens a list of the four
   ways, each with a sentence and three examples of its own: A, C; A only; A, B, where A and C are right, for 1 point.
   The app's own scoring works the examples out. The section shows the picked way, its sentence and one example. The
   answer key opens the same list for a question.

**Not the same as** picking two letters on a choose-one key: there, either letter is right and a student shades one.

**Approach set aside:** a fifth pill beside T / F and A to E: five don't fit, and the number of letters would be lost.

## Tasks (test first)

1. `section_cards.dart`: `isSelectAll`, `isFormSection`, `withSelectAll`, `withChoices`, `SelectAllField`, on each card.
2. `quiz_form.dart`: `simple`, `sectionLabel`, the one-section card.
3. Goldens, CHANGELOG, GLOSSARY if it names section types, canvas.
