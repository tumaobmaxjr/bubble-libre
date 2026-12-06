# Paper saver: design

Source: the owner's decision of 2026-12-06 (translated): "1 per page" stays the default in New quiz; "2 per page" gets
a small, friendly paper-saving cue ("save mother earth" in spirit). Boards: `2026-12-06-paper-saver/PaperSaver.dc.html`
and `PaperSaverDark.dc.html` (390 × 2520 each). Their "Before" crops are today's goldens `new_quiz_per_page(_dark).png`.

## Decisions

1. **1 per page stays the default.** It gets nothing new: no grey-out, no warning, no guilt.
2. **The cue lives on the 2 per page option itself,** as a third line under "cut in half": a leaf glyph and the words
   `half the paper`. No banner, no tooltip, no animation.
3. **Words carry it, not colour or the leaf.** The leaf is decorative (`excludeSemantics`); TalkBack reads the words.
4. **Colour.** Unselected, the leaf and words are `passed` (the existing green token). Selected, the segment is `ink`
   as today, and the leaf and words turn `paper` with the rest of its text, so contrast never drops on ink.
5. **Off or locked.** The cue dims with the option (opacity .4, as today), and the reason is read after it.
6. **Both segments are the same height.** The 2 per page segment now has three lines; the row stretches so the
   selected "1" pill fills the track's height, as on the board.
7. **Nowhere else changes.** Checked:
   - **New quiz footer** (`new_quiz_screen.dart` `_summary`): stays `20 questions · Grade 8 Malunggay · 2 per A4 page`.
     It is one line that already fills a 360 phone, and the choice is made by then. Adding `· half the paper` would
     wrap it to two lines on most class names. (The brief offered it as optional; this is the reason it is left out.)
   - **More options summary:** stays `Mon, Nov 9 · 6 ID digits · 2 per page`. It lists settings only.
   - **Edit quiz:** uses the same `QuizForm`, so the cue comes for free, locked state included. The change sheet title
     `Sheets per page 1 → 2` is about reprinting, and stays.
   - **Class sheet:** never names the format; nothing to change.
   - **Print preview** (`sheet_preview.dart`): its label stays `Preview of the sheet, 2 sheets per A4 page, cut in half`.

## Exact copy

| Where | Text |
|---|---|
| 2 per page option, third line | `half the paper` |
| Its TalkBack label | `2 per page, cut in half, uses half the paper` (then `. <reason>` when off or locked, as today) |
| 1 per page option | unchanged: `1` / `full page`, label `1 per page, full page` |

Lowercase, to match `full page` and `cut in half` on the same control.

## The glyph

A new `BoardIcons.leaf`, in the house stroke style (24 viewBox, round caps and joins):

```
M5 19C5 10 10 5 19 5c0 9-5 14-14 14z M5 19l7-7
```

A leaf with its stem toward bottom-left. Size 14, stroke as the other `BoardIcon`s, colour as in Decision 4.
It sits before the words with a 4 gap, centred on the line. At large text it scales with the text (14 × scale) and the
words may wrap under it.

## Tokens and contrast

| Theme | Cue on | Colour | Background | Contrast |
|---|---|---|---|---|
| Light | unselected | `passed` #1F6E45 | `soft` #F2F3F0 | 5.59:1 |
| Light | selected | `paper` #FBFBF8 | `ink` #1B1E21 | 16.2:1 |
| Dark | unselected | `passed` #74D49B | `soft` #24272A | 8.32:1 |
| Dark | selected | `paper` #151718 | `ink` #F2F1EC | 15.9:1 |

Type: `sheetText(12, weight: FontWeight.w700)`, as the `cut in half` line. No new tokens.

## Large text, 2×

The cue wraps (leaf on its own line, then the words over two lines at 360 wide). The segment grows; both segments stay
the same height. Nothing is cut or ellipsised.

## Boards

| Board | Shows |
|---|---|
| `PaperSaver` / `PaperSaverDark` | Before. After, 1 per page selected (the cue in green). After, 2 per page selected (the cue in paper colour). Off or locked (dimmed, reason read). Large text 2×. Where else the choice shows: More options summary and footer, unchanged |
