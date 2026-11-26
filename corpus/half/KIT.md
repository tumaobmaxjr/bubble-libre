# BubbleLibre half-page photo kit

This kit checks that the app reads answer sheets printed two to an A4 page and cut in half. Please read it once,
then print, cut and film. It takes about an evening. Never write real student names or IDs on the sheets.

## 1. Print

Use plain white A4 paper and the printer teachers use. In the print window choose **Actual size** (100%), never
"Fit to page". Print:

- `blank.pdf` (1 page): its two blank halves are sheets 01 and 07. You shade these by hand
  with a pencil. `how-to.pdf` says what to shade on each. Write "Sheet 01" or "Sheet 07" on the Name line.
- `filled.pdf` (5 pages): the other 10 sheets, already filled in.
- `uncut.pdf` (3 pages): **Do not cut these.** The top half is filled in and the bottom half is blank.
- `glare.pdf` (6 sheets): sheets for the glare check, see part 5.
- Print page 4 of `filled.pdf` once more, this time with **Fit to page**. Its two halves are extra sheets.
- Photocopy page 5 of `filled.pdf` (any copier). Use the photocopy's halves as sheets 11 and
  12 instead of the printed ones.

## 2. Cut

Cut each page in half along the dashed line ("Cut here"), except:

- page 1 of filled.pdf (sheets 02 and 03): cut about **4 mm above** the dashed line (a little high).
- page 2 of filled.pdf (sheets 04 and 05): cut about **4 mm below** the dashed line (a little low).
- page 3 of filled.pdf (sheets 06 and 08): do not use scissors. Fold the page on the dashed line and **tear** it.
- `uncut.pdf`: **Do not cut.**

The wrong cuts are on purpose: real teachers cut crooked.

## 3. Film the sheets

Use the Realme phone, video, 30 seconds per video. For each half sheet film three videos: under a **lamp**, near a
**window**, and in a **shadow**. Move slowly, tilt the phone, go near and far, turn the flash on once, and keep all
four black corner squares in view. Put the sheet on a table, and for a few videos on a dark desk.

Name each video `sNN-realme-<light>.mp4`, where NN is the number on the sheet's Name line and the light is
`lamp`, `window` or `shadow`. Example: `s05-realme-window.mp4`. For the Fit-to-page extra sheets use
`realmefit` instead of `realme` (`s09-realmefit-lamp.mp4`).

## 4. Film the uncut pages

For each page of `uncut.pdf`, one 30-second video under the lamp: 10 seconds with the whole page in view, 10
seconds close on the top half only, 10 seconds close on the bottom half only. Name them `uNN-realme-lamp.mp4`.

## 5. Glare

Glare is bright light that makes the paper shine. Print `glare.pdf`. Cut the 3 half sheets (g01 to
g03) on the dashed line. The other 3 sheets (g04 to g06) are full pages: do not cut them. Each
has one very faint mark on purpose. The bottom half of the last half-sheet page is a blank spare. Set it aside; do not film it. Film each sheet once, 30 seconds, as in part 3, in the light below:

- **shine**: under a ceiling light or lamp, tilted until you see a bright shine on the paper.
- **window**: near a window, with the sun falling straight on the sheet.
- **yellow**: under a yellow (warm) light.

- g01 and g04: shine
- g02 and g05: window
- g03 and g06: yellow

Name them `gNN-realme-<light>.mp4`, for example `g01-realme-shine.mp4`.

## 6. Scan in the app

Use the test build of the app that shows "Sheets per A4 page" (ask the developer for it). The sheets above
are not used here: print new ones from the app.

- Make a new quiz: 20 questions, A to D, 6-digit student IDs, **2 per page**.
- Print it from the app at Actual size, 6 pages, and cut each page in half.
- Fill in the 12 halves with pencil (any answers, any 6-digit ID). Number each half on the Name line and
  write its answers on paper.
- Turn on auto-capture and scan the 12 halves one after another, as a stack, once.
- Write down what the screen said for each half (saved, needs a check, or a card asking you to cut).

## How many videos

- Sheets: 12 sheets x 3 lights = 36 videos
- Uncut pages: 3 videos
- That is the main check: **39 videos**
- Fit-to-page extra sheets: 2 x 3 = 6 videos
- Glare: 6 videos
- **Total: 51 videos**

Send all the videos to the developer. Keep the sheets until they say the results are in.

## For the developer

`bubblelibre frames <videos> half/frames`, then
`bubblelibre eval half/frames half/template.json half/template-full.json`.
