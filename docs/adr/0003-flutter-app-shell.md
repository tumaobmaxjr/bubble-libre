# ADR-0003: Flutter for the mobile app

**Status:** Accepted · **Date:** 2026-11-03

## Context

One codebase must target Android and iOS, use the camera with a live preview, store data
locally, and call a native C++ engine (ADR-0002).

## Decision

The app is written in **Flutter** (Dart). The engine is called through `dart:ffi`. Local data
lives in SQLite.

## Consequences

- One UI codebase, mature camera and SQLite plugins, straightforward FFI to C/C++.
- React Native with a JSI module would also work with the same engine; Flutter was chosen for
  simpler FFI and more predictable rendering across cheap Android devices.
- The repo's Playwright setup cannot test a native app. App UI tests use Flutter integration
  tests (or Maestro). Playwright stays only if a web tool, such as a template designer, is added.
