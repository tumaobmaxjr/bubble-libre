# Photo corpus (ADR-0007)

Real photos of hand-filled BubbleLibre sheets. The sheets come from a **photo kit**, so every
photo is labelled before it is taken. See `KIT.md` for how to fill and photograph them.

    corpus/
      template.json          the kit's sheet (50 questions A–D, template id 1002)
      s01.json … s05.json    labels: what each sheet was filled with (s01 by hand, s02-s05 printed)
      s03-pixel7-lamp-f001.jpg   a frame from a video of sheet 3 (uses s03.json)
      s03-pixel7-window.jpg      a photo of the same sheet

- Regenerate the printables (`how-to.pdf`, `sheet.pdf`, `filled.pdf`, not committed) with
  `cd engine && .venv/bin/bubblelibre kit sheets/50-abcd.json ../corpus --count 5 --seed 1`.
- Sheets 02-05 come printed already filled (`filled.pdf`), so only sheet 01 is shaded by hand.
  Printed marks test the camera, light, angle and paper; sheet 01 covers real graphite shine and
  a real eraser smudge.
- Record a video per sheet (`sNN-<phone>-<light>.mp4`) and run
  `bubblelibre frames sNN-*.mp4 ../corpus`: one labelled photo every half second.
  Or name single photos `sNN-<phone>-<condition>.jpg`.
- No real student data: write "Sheet NN" on the Name line.
- `expect_flags` lists the deliberately unclear questions (faint, double, erased).
- CI runs `bubblelibre eval corpus corpus/template.json`; any silent error fails the build.
