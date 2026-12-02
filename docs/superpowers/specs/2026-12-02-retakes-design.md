# Retakes, excused and exempt: design

Plan: `~/.claude/plans/peaceful-popping-crab.md` (owner's answers 2026-12-02). Boards: `2026-12-02-retakes/*.dc.html`,
same tokens, type and components as `2026-11-06-scan-anywhere/`.

**No new colour.** Tries use the muted copy glyph; Excused and Exempt use the existing `soft` fill with `muted` words.
`MarkCellsDark` checks dark: `#A3A7AB` on `#24272A` is about 6:1. One new icon: `BoardIcons.retake` (circular arrow, path in
`QuizMenuRetake`). All tap targets are 48 or more.

## Boards

| Board | Shows |
|---|---|
| `ScanAlready` | The Already scanned card: first sheet from an earlier day, from today, with 2 tries already, and the Saved card after |
| `RetakeRule` | The "which score counts" sheet, nothing picked yet |
| `RetakeRuleEdit` | Edit quiz > More options: rule set; rule not chosen yet; on a retake quiz |
| `QuizMenuRetake` | Quiz options with Make a retake quiz |
| `NewQuizRetake` | New quiz prefilled as "Math Quiz 3 retake" |
| `TriesMark` | The tries mark in the Students tab cell, Results row and student summary row |
| `TriesList` | The tries sheet: a try to check, a retake quiz with 25 questions, the counted try, a try below pass |
| `MarkStudent` / `MarkStudentClear` | The mark sheet, unmarked and marked |
| `MarkCells` / `MarkCellsDark` | Cells, pills, the summary card before Done and when Done, the Missing list, and a summary row |

## Decisions

1. **Already scanned: the filled button follows the first sheet's date.** With 2 or more tries it follows the latest
   try's date instead, so a fast tap on the same paper can't add a duplicate. If the first sheet is from an earlier day,
   **Save as retake** is filled: a sheet from another day is almost always a retake, and saving it loses nothing. If the
   first sheet is from today, **Replace** stays filled, as it is now: the second sheet is usually the same paper scanned
   again. Layout: two outlined buttons in a row, with the filled one full width under them (the ScanAsks pattern). The
   buttons keep their places and only the filled one moves, so a teacher scanning fast can't tap the wrong button by
   habit.
2. **With 2 or more tries, the labels say which try.** The buttons are Don't save, Replace try N and Save as try N+1.
   "Keep first" would be wrong once there are several tries. Replace only replaces the latest try.
3. **The rule sheet blocks the first retake, and has no default.** When the rule is not set, Save as retake (or Make a
   retake quiz) opens `RetakeRule`. Nothing is picked at first, and the main button stays off until the teacher picks
   one. **Back** returns to the card, and nothing is saved, so there is never a retake without a rule. The button repeats
   the action: Save as retake, or Make retake quiz.
4. **The rule lives on the original quiz.** In Edit quiz it sits at the end of More options as a two-way segment. It
   shows on every quiz. Before it is set, neither side is picked. On a retake quiz it is read-only, with a link to the
   original. Changing it re-scores nothing.
5. **Retake quizzes point at the original.** A retake of a retake gets `retake_of` = the original, and is named
   "Math Quiz 3 retake 2". In its menu the row reads "Make another retake quiz".
6. **The cell shows one score: the counted one.** It has a small "copy-glyph N" under it. If the counted try comes from a
   retake quiz with a different number of questions, the cell shows the percent ("84%") instead of a count, because
   17/20 and 21/25 can't share a column. The Results row and the report row say "N tries" in full.
7. **Where the tries list opens.** On the student summary, tapping a quiz row that has tries opens `TriesList`. A row
   with one try opens the sheet, as it does now. A Results row still opens the summary (or the sheet to check), as it
   does now. Each try in the list opens its own sheet.
8. **A try to check comes first.** It shows the yellow Check pill, and Check wins on the Results row and the cell. It
   doesn't count until it is checked. While it waits, the counted score comes from the finished tries.
9. **Excused and Exempt look calm on purpose.** They use a soft fill with muted words: nothing is left to do. Missed
   stays plain words, Removed keeps its outline, and red stays for scores below pass.
10. **Where to mark a student:**
    - **Results, Missing list:** a 48×48 ⋮ button on each row (the row still opens the summary). Marked students move to
      a section under it, "Excused or exempt · N", so they are easy to find and clear.
    - **Students tab:** a Missed, –, Excused or Exempt cell opens the mark sheet. The rest of the row opens the summary.
      Score cells don't change.
    - **Student summary:** a row with no try (Missed, –, Excused or Exempt) opens the mark sheet.
    - A teacher can mark a student before the quiz is Done, for example when a sick day is known ahead.
11. **How the counts read.** Marked students leave both numbers. 40 students with 2 marked give "36 of 38 scanned",
    then "37 scanned, 1 absent" when Done. The bar's legend adds "2 excused or exempt", so 38 is explained. Done means
    every student who isn't marked has a try. On the summary, Quizzes taken counts only the quizzes the student must take
    ("2 of 2").

## Copy

| Where | String |
|---|---|
| Card title | `Already scanned: {Last, First}` (unchanged) |
| Card line, 1 try | `A sheet was saved {Nov 4}, {9:42 AM}. Save this as a retake, or keep just one?`; today: `A sheet was saved today, {9:42 AM}. Replace it, keep it, or save this as a retake?` |
| Card line, N tries | `{N} tries saved, the last {Nov 11}. Save this as try {N+1}, or keep just those?` |
| Card buttons | `Keep first` · `Replace` · `Save as retake`; N tries: `Don't save` · `Replace try {N}` · `Save as try {N+1}` |
| Saved card line | `{ID} · Saved as try {N}` |
| Check screen `askReplace` | Title `{name} is already scanned`, content `Replace it, keep the first, or save this as a retake?`, actions `Keep the first` · `Replace` · `Save as retake` (filled by the same date rule) |
| Rule sheet | Eyebrow `{Quiz} · first retake`; title `If a student retakes, which score counts?`; body `Every try stays on the record. This picks the one used in the average and the class record.` |
| Rule options | `Highest` / `Their best try counts.` · `Latest` / `Their newest try counts, even if it is lower.` |
| Rule note | `Applies to {Quiz} and its retake quizzes. You can change it in Edit quiz, under More options.`; buttons `Back` · `Save as retake` (or `Make retake quiz`) |
| Edit quiz field | Label `If a student retakes, which score counts?`; help when set `Their best try counts.` / `Their newest try counts.` + ` Changing this re-scores nothing: it only picks a different try.`; when not set `Not chosen yet. The app asks at the first retake.`; on a retake quiz `{Highest}, set on {Quiz}` + link `Open {Quiz}` |
| Quiz menu | `Make a retake quiz` / `New questions or key, same students. Scores count as tries.`; on a retake quiz `Make another retake quiz` |
| New quiz note | `Retake of {Quiz}.` (bold) + ` Scores count as tries for the same students in {classes}. {Highest} counts.`; name `{Quiz} retake` (`{Quiz} retake {n}` after the first); key row `Copied from {Quiz} · change it if the questions change` |
| Tries mark | `{N} tries` (glyph + number only in the 60-wide cell); screen reader: `{score}, {N} tries` |
| Tries sheet | Eyebrow `{Last, First} · {Quiz}`; title `{N} tries`; line `{Highest} counts. Change it in Edit quiz.`; row `Try {n} · {Nov 18}` / `{quiz name}[ · {25} questions]`; pill `Counts`; waiting `Doesn't count until checked`; foot `Each try is scored on its own quiz's key and compared by percent. A tie goes to the newer try.`; a try on a quiz with no key `Answer key not set` |
| Legend (Students tab) | `{glyph}2: tries, the score shown counts` · `%: counted try is a retake quiz of a different length` |
| Mark sheet | Eyebrow `{Quiz} · {date}`; title `{Last, First}`; status `No sheet scanned` or the pill |
| Mark rows | `Mark excused` / `Missed it for a good reason. May still hand in a make-up.` · `Mark exempt` / `Doesn't have to take this quiz.` · `Clear mark` / `Back to Missed: counts as missing again.` · `Mark exempt instead` / `Mark excused instead` |
| Mark sheet foot | `Excused and exempt students are not missing or absent, and are left out of the average. If a sheet is scanned later, it counts.` |
| Pills / cells | `Excused` · `Exempt` |
| ⋮ button label | `Mark {Last, First} excused or exempt` |
| Results section | `Excused or exempt · {N}` |
| Summary bar legend | `{N} excused or exempt` |
| Retake quiz, Home / Quizzes / Quiz screen | `{N} sheets · retake of {Original}` in place of the progress pill (N = its own sheets); it is never the in-progress card |
| Retake quiz, Results | One line under the header: `With {Original}: every try counts there.` |
| Excel | The cell reads `Excused` / `Exempt`; there is one counted score per student |

## States and rules (from the plan)

- Each try is its own `sheets` row, with no limit. `countedTry(tries, rule)` compares percents, gives ties to the latest,
  and skips tries still to check or waiting for a key.
- If any try is waiting, the cell shows the Check tile, or "–" when the quiz has no key: a waiting try could be the higher one, so no score is shown.
  Results flags that row the same way: no score, status `No key yet`, and it is left out of the stats.
- A mark is ignored while a try exists, and comes back if the tries are deleted. The mark sheet never opens for a student
  with a try.
- `student_marks` is deleted with its quiz or student. It is in schema 7 and in the backup.

## Owner's answers (2026-12-02)

1. **Filled button:** keep the date rule. An earlier day fills Save as retake; the same day fills Replace. Save as retake is always offered.
2. **Percent in the cell:** yes. When the counted try comes from a retake quiz with a different number of items, the cell shows a percent. The tries list shows each try's own count, for example "27 / 30".
3. **Results rows:** every row opens the student summary, as rows do today. Tapping the "2 tries" mark opens the tries list.
