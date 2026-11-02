# Photo corpus (ADR-0007)

Real photos of hand-filled BubbleLibre sheets. The sheets come from a **photo kit**, so every
photo is labelled before it is taken. See `KIT.md` for how to fill and photograph them.

    corpus/
      template.json          the kit's sheet (50 questions A–D, template id 1002)
      s01.json … s20.json    labels: what each sheet copy was filled with
      s07-pixel7-lamp.jpg    a photo of sheet 7 (uses s07.json)
      s07-pixel7-window.jpg  another photo of the same sheet

- Regenerate the printables (`sheet.pdf`, `fill-sheets.pdf`, not committed) with
  `cd engine && .venv/bin/bubblelibre kit sheets/50-abcd.json ../corpus --count 20 --seed 1`.
- Name photos `sNN-<phone>-<condition>.jpg`.
- No real student data: write "Sheet NN" on the Name line.
- `expect_flags` lists the deliberately unclear questions (faint, double, erased).
- CI runs `bubblelibre eval corpus corpus/template.json`; any silent error fails the build.
