# Photo corpus (ADR-0007)

Real photos of hand-filled BubbleLibre sheets, each with a label file of the same name:

    corpus/
      pixel7-lamp-001.jpg
      pixel7-lamp-001.json   {"responses": {"q1": "B", ...}, "expect_flags": ["q7"]}

- No real student data: fill sheets with made-up names and IDs.
- Name photos `<phone>-<condition>-<nnn>` (e.g. `iphone12-shadow-003`).
- `expect_flags` lists questions that were deliberately made unclear (faint, double, erased).
- CI runs `bubblelibre eval corpus engine/templates/*.json`; any silent error fails the build.
