# ADR-0006: Offline by construction: no network permission

**Status:** Accepted · **Date:** 2026-11-03

## Context

The app handles student data. "No student data leaves the phone" should be verifiable, not a
promise.

## Decision

- The Android app does not declare the `INTERNET` permission.
- The iOS app contains no networking code and no analytics or crash-reporting SDKs.
- Data leaves the phone only when the teacher explicitly exports it (CSV, PDF, share sheet).
- Scan images are kept only as long as the teacher chooses (default: until the result is
  confirmed).

## Consequences

- Anyone can check the guarantee by inspecting the manifest or the dependency list.
- No cloud sync, no telemetry, no remote crash reports. Bug reports rely on teachers exporting
  a debug bundle by hand.
