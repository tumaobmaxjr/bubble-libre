# ADR-0001: Print our own sheets with fiducial markers

**Status:** Accepted · **Date:** 2026-11-03

## Context

Reading arbitrary third-party answer sheets means guessing the layout from the image: finding
the page, the grid, and every bubble with no prior knowledge. That is fragile on real-world
photos (shadows, angles, cheap printers), which is exactly where BubbleLibre must be accurate.

## Decision

BubbleLibre reads only sheets it generated itself.

- A **template** is a JSON document describing the page size, the blocks of questions, each
  question's answer type, and the exact position of every bubble in template coordinates (mm).
- The app renders a template into a printable **sheet** (PDF). Every sheet carries four
  **ArUco markers** at the corners. The marker IDs encode the template ID, so a scan
  identifies its template on its own.
- At scan time the markers give a homography from the photo to the template's canonical space,
  so every bubble position is known, never searched for.

## Consequences

- Detection reduces to "find four markers", which is robust and fast enough for a live preview.
- Teachers must print BubbleLibre sheets. Existing vendor sheets (Scantron, Remark, etc.) are
  **out of scope** for v1. Importing them can be added later as a template-authoring feature,
  as long as the sheet has four recognisable anchor points.
- The template format is a public contract between the sheet generator and the engine and
  must be versioned (`"format": 1`).

## Notes

- **2026-11-03: marker id scheme.** Markers use ArUco `DICT_5X5_1000`. Each corner owns a block
  of 250 marker ids: `marker_id = corner × 250 + value`. The top corners carry
  `template_id // 250`, the bottom corners `template_id % 250`, so templates 0–62,499 are
  possible and any 3 of the 4 markers still identify the sheet. Markers whose values disagree
  raise "markers disagree" instead of reading the sheet, and so does the same marker seen twice:
  templates in one block of 250 ids share their top markers, so two stacked sheets would otherwise
  be aligned on the wrong sheet's marker. Known limit: a photo mixing two sheets
  whose combined id is itself a known template is not caught by the ids alone.
- **2026-11-03: all four markers are required to read a sheet.** Three markers still identify the
  template, but the first real photos (720p video frames of the photo kit) showed that a homography
  from 3 markers leaves the far corner's perspective to guesswork: hiding one marker on clean
  4-marker frames turned 0 silent errors into 42–295. A photo with fewer than 4 markers is now
  refused with "retake with all four corner squares in view"; auto-capture waits for 4.
