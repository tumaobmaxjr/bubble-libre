# Paper saver: implementation plan

> **For agentic workers:** one task, run as a supervised Orca worker (Sonnet builds, Opus reviews). Steps use `- [ ]`.
> Work test first (superpowers `test-driven-development`): write the failing test, see it fail, then make it pass.

> **Owner change, 2026-12-06:** the icon is a tree (not a leaf) and the words are "saves paper and trees".

**Goal:** the "2 per page, cut in half" option in Sheets per A4 page shows a tree and `saves paper and trees`, and TalkBack
reads `saves paper and trees`. 1 per page stays the default. Nothing else changes.

**Spec:** `docs/superpowers/specs/2026-12-06-paper-saver-design.md`; boards in `docs/superpowers/specs/2026-12-06-paper-saver/`.

**Architecture:** no schema, pref or package change. One new icon (`BoardIcons.tree`); one change in
`QuizForm._perPage` (`app/lib/widgets/quiz_form.dart`). Edit quiz uses the same form.

**Run:** from `app/`, `~/development/flutter/bin/flutter test <path>`. Export first:
`PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=~/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`.
Branch: `half-page-on`.

## Task 1: the paper-saving cue on 2 per page (Sonnet)

**Files:**
- Modify: `app/lib/widgets/board_icons.dart` (add `tree`)
- Modify: `app/lib/widgets/quiz_form.dart` (`_perPage`, around line 1130)
- Test: `app/test/screens/new_quiz_screen_test.dart` (group `Sheets per A4 page`)
- Test: `app/test/screens/edit_quiz_screen_test.dart` (the locked case)
- Goldens: `new_quiz_per_page.png`, `new_quiz_per_page_dark.png`, `new_quiz_screen_open.png`,
  `new_quiz_screen_dark_open.png` if it exists, and any Edit quiz golden that shows More options open.

- [ ] **Step 1: failing tests** in the `Sheets per A4 page` group of `new_quiz_screen_test.dart`:

```dart
testWidgets('2 per page says it saves paper and trees, in words', (tester) async {
  await open(tester);
  expect(find.text('saves paper and trees'), findsOneWidget);
  expect(find.bySemanticsLabel('2 per page, cut in half, saves paper and trees'), findsOneWidget);
  expect(find.bySemanticsLabel('1 per page, full page'), findsOneWidget); // 1 per page gets no cue
});

testWidgets('the cue is green when 2 is not picked, and paper colour on the ink pill when it is', (tester) async {
  await open(tester);
  final p = tester.element(find.text('saves paper and trees')).palette; // or the helper the other colour tests use
  Color cue() => tester.widget<Text>(find.text('saves paper and trees')).style!.color!;
  expect(cue(), p.passed);
  await _tap(tester, 'cut in half');
  expect(cue(), p.paper);
});
```

  In `edit_quiz_screen_test.dart`, in the locked test (around line 700), add:
  `expect(find.bySemanticsLabel(RegExp(r'^2 per page, cut in half, saves paper and trees\. Locked')), findsOneWidget);`

- [ ] **Step 2: run them and see them fail** (`flutter test test/screens/new_quiz_screen_test.dart test/screens/edit_quiz_screen_test.dart`).

- [ ] **Step 3: the icon.** In `board_icons.dart`, next to the others:
  `static final tree = BoardIcon._(['M12 3l6 8h-3l4 6H5l4-6H6z', 'M12 17v4']);`

- [ ] **Step 4: the option.** In `_perPage`:
  - The label: `'$n per page, $small${n == 2 ? ', saves paper and trees' : ''}${why == null ? '' : '. $why'}'`.
  - Under the `small` text, for `n == 2` only, a centred `Wrap` (so it wraps at large text) with
    `crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, spacing: 4`:
    `BoardIcons.tree(size: 14 * textScale, color: cue)` and
    `Text('saves paper and trees', textAlign: TextAlign.center, style: sheetText(12, weight: FontWeight.w700, color: cue))`,
    where `cue = on ? p.paper : p.passed`. Use the same `textScaler` scaling the other board icons next to text use;
    if there is none, `MediaQuery.textScalerOf(context).scale(14)`.
  - Keep the segment's vertical padding small (6) so the three lines fit the 52 minimum at 1×.
  - Both segments the same height: wrap the `Row` in `IntrinsicHeight` and give it
    `crossAxisAlignment: CrossAxisAlignment.stretch`, so the selected "1" pill fills the track (board §1).
  - The `Opacity(.4)` for an off or locked option already covers the cue; nothing extra.

- [ ] **Step 5: run the tests, see them pass.**

- [ ] **Step 6: goldens.** Run the two test files with `--update-goldens`. Open each changed PNG and compare it with
  the boards `PaperSaver` / `PaperSaverDark` §1 and §2: the tree and `saves paper and trees` under `cut in half`, green on the
  unselected segment, paper colour on the ink pill, both segments the same height. `expectGuidelines` must still pass
  (contrast and tap targets). Then run the whole suite; no other golden may change.

- [ ] **Step 7: large text.** One check at `textScaler: TextScaler.linear(2)` (board §4): no overflow, the cue text is
  found, and `expectGuidelines` passes. A golden is not needed.

- [ ] **Step 8: commit** `feat(new-quiz): a paper-saving cue on 2 per page`, ending with the Co-Authored-By line.

- [ ] **Step 9: website issue.** *(Skipped by the worker: the coordinator files it.)* This changes what users see. Open an issue in `tumaobmaxjr/bubblelibre-website`
  naming the change (2 per page now says `saves paper and trees`, with a tree) and the goldens touched (Step 6), so the site
  can be synced with `sync-with-app`. The coordinator does this if the worker may not post to GitHub.

**Done when:** the new tests pass, the full suite passes, the changed goldens match the boards, and no screen besides
New quiz and Edit quiz's More options changes.
