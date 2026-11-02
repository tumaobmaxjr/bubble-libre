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
