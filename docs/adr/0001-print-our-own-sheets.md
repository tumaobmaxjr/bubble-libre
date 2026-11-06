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
  be aligned on the wrong sheet's marker.
- **2026-11-06: new quiz ids are random, and share no high or low value with a live quiz.** The top markers
  carry `id ~/ 250`, the bottom ones `id % 250`. A page showing the top of one sheet and the bottom of
  another in ONE camera pose (a folded or torn sheet lying on another) has every marker lined up, and nothing
  in the image tells it from a real sheet: with consecutive ids, which share their top markers, top of A plus
  bottom of B decodes to exactly B and is scored as B with A's student and no flag (all layouts; measured).
  Checking the markers' shape cannot separate it (a registered mix has a smaller residual than a real
  photo). So `nextTemplateId` picks at random among ids whose high and low values no live or deleted quiz
  has (a deleted quiz's printed sheets are still out there), then, if those run out, among ids whose values
  no live quiz has: the mix then decodes to an id that is not a quiz, and `identifyTemplate` refuses it as
  "markers disagree".
  An id is never reused: deleted ids are kept in the pref `used_template_ids` (a JSON list), the old
  `highest_deleted_template_id` stays as a frozen floor for data from before this change (no new id at or
  below it), and a restore carries the phone's used set, floor and every live id into the restored database.
  A random id does not raise the floor, so the id space is not used up. The printed format and the Python
  engine are unchanged. Mixes that can still be scored silently (limits):
  1. Two sheets of the same quiz: a folded sheet over another student's sheet of the same quiz has the same
     ids, so it reads as that quiz, with the top sheet's student and the other student's answers below the
     fold. No id rule can catch it, and it is the likeliest mix in a class stack. Hand check 1 in the spec.
  2. Quizzes made before this change keep their consecutive ids and stay exposed to each other (test
     `one_pose_mix_of_old_consecutive_ids_known_limit`).
  3. With about 250 live quizzes every high or low value is taken, so any unused id is handed out.
  4. Sheets from another phone, or a deleted quiz's sheets once the unused values run out, can share a high
     or low value with a quiz on this phone. Random ids make a match rare, not impossible.
- **2026-11-03: all four markers are required to read a sheet.** Three markers still identify the
  template, but the first real photos (720p video frames of the photo kit) showed that a homography
  from 3 markers leaves the far corner's perspective to guesswork: hiding one marker on clean
  4-marker frames turned 0 silent errors into 42–295. A photo with fewer than 4 markers is now
  refused with "retake with all four corner squares in view"; auto-capture waits for 4.
