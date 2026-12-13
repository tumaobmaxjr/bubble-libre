# ADR-0006: Offline by construction: no network permission

**Status:** Accepted, amended by ADR-0010 · **Date:** 2026-11-03

## Context

The app handles student data. "No student data leaves the phone" should be verifiable, not a
promise.

## Decision

- The Android app does not declare the `INTERNET` permission.
- The iOS app contains no networking code and no analytics or crash-reporting SDKs.
- Data leaves the phone only when the teacher explicitly exports it (CSV, PDF, share sheet).
- A small straightened copy of each scanned sheet is kept with the sheet as evidence (issue #5,
  which replaces "only until the result is confirmed"), in the app's private database. It goes when
  the sheet goes and is in no export. The camera's original is deleted at once.
- Android Auto Backup is off, so the system cannot copy student data or photos to the cloud.

## Consequences

- Anyone can check the guarantee by inspecting the manifest or the dependency list.
- No cloud sync, no telemetry, no remote crash reports. Bug reports rely on teachers exporting
  a debug bundle by hand.
