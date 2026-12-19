# ADR-0008: Project license

**Status:** Accepted · **Date:** 2026-11-03, decided 2026-12-19

## Context

The repository is public so that people can trust what the app does and see how it is built. The owner wants it to be open
source, and does not want someone to turn the work into a closed app.

## Options

- **GPL-3.0:** anyone who distributes an app made from this code must share its source under the same license.
- **MIT or Apache-2.0:** anyone may use the code, in closed apps too.
- **All rights reserved:** people may only read the code. It was in `LICENSE` for a few hours on 2026-12-19.

## Decision

GPL-3.0 (owner, 2026-12-19). The BubbleLibre name, the logo, and the donation card are not part of it.

## Consequences

- Others may change, publish, and sell their version, but they must share its source and use their own name.
- The copies people already have keep this license, even if a later version uses another.
- Every package must be compatible with GPL-3.0. On 2026-12-19 they were all BSD, MIT, Apache-2.0, or MPL-2.0. Check a new one
  before adding it.
- Code from other people stays theirs. Changing the license later would need their agreement too.
- The website and the Play listing may now say "open source". The rule against it, from before this decision, is over.
