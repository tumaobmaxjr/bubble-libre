# Engine v1 additions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the Python reference engine everything the v1 app flow needs from it: room for many
quizzes per phone, a Name field the app can crop, automatic sheet layout from a list of sections,
an answer key read from a scanned sheet, and scores that are blank while flags are unchecked.

**Architecture:** Four changes to the existing `engine/bubblelibre` package. Template format stays
`"format": 1`; new fields are optional, so existing templates still load. A new `layout.py` turns a
*quiz spec* (sections) into a template dict that `template.from_dict` already accepts.

**Tech Stack:** Python ≥ 3.11, OpenCV (`cv2.aruco`), NumPy, pytest. Run everything from `engine/`
with `.venv/bin/python` / `.venv/bin/pytest` (create with
`python3 -m venv .venv && .venv/bin/pip install -e '.[dev]'` if missing).

**Spec:** `docs/superpowers/specs/2026-11-03-bubblelibre-v1-app-design.md` (section "Engine work
this needs" plus the decisions it cites). Also read `GLOSSARY.md` and `docs/adr/0001`, `0004`,
`0005`.

## Global Constraints

- Zero silent errors: no change may make a wrong reading come out unflagged (ADR-0005).
- Student ID: digits only, length 4–12 per quiz, default 6; IDs are strings so leading zeros survive.
- Scoring: 1 point per question; exact match; select-all exact only (no partial credit); matrix and
  ordinal scale are `record_only`.
- A student with an unchecked flag on a scored question gets a blank score and status `needs review`.
- Paper sizes: `a4` = 210 × 297 mm, `letter` = 215.9 × 279.4 mm.
- One page per sheet; multi-page is a non-goal.
- Existing tests keep passing except where a task explicitly changes an assertion.
- Use the glossary's terms in names and messages (template, sheet, marker, response, flag, answer key).

## Review Focus

1. A quiz spec that does not fit on one page → `LayoutError` naming the section, never overlapping
   or off-page bubbles. (Task 3, `test_too_many_questions_raises_layout_error`)
2. A photo whose markers disagree (two different sheets in one photo, or a misdetected marker) →
   `ScanError`, never read against either template. (Task 1, `test_markers_from_two_templates_raise`)
3. An answer-key sheet with a blank or double-marked question → that question is listed for the
   teacher to fix, never stored as a key of `None`. (Task 4, `test_key_from_scan_lists_unclear_questions`)
4. A student ID starting with zeros (`"004217"`) → kept exactly, as a string. (Task 4,
   `test_student_id_keeps_leading_zeros`)
5. A flag on a record-only question (matrix) must not blank the score; a flag on a scored question
   must. (Task 4, `test_record_only_flag_keeps_score`)

---

### Task 1: 62,500 template IDs, encoded across marker pairs

Today marker id = `template_id * 4 + corner` (DICT_5X5_1000), which allows 250 templates.
New scheme: each corner owns a block of 250 marker ids, `marker_id = corner * 250 + value`.
Corners 0 (top-left) and 1 (top-right) carry `value = template_id // 250`; corners 2
(bottom-right) and 3 (bottom-left) carry `value = template_id % 250`. Any 3 markers therefore
contain at least one of each pair. `MAX_TEMPLATE_ID = 62499`.

**Files:**
- Modify: `engine/bubblelibre/template.py:18-19` (constant + comment), `:88-89` (`marker_ids`)
- Modify: `engine/bubblelibre/scan.py:100-111` (`identify_template`)
- Test: `engine/tests/test_markers.py` (new)

**Interfaces:**
- Produces: `Template.marker_ids() -> dict[int, int]` (corner → marker id, new scheme);
  `template.decode_marker(marker_id: int) -> tuple[int, int]` returning `(corner, value)`;
  `MAX_TEMPLATE_ID = 62499`. `scan.identify_template(markers, templates) -> Template` keeps its
  signature.

- [ ] **Step 1: Write the failing tests** in `engine/tests/test_markers.py`

```python
def test_marker_ids_split_template_id_across_pairs():
    t = from_dict({"format": 1, "id": 1234, "blocks": []})
    assert t.marker_ids() == {0: 4, 1: 254, 2: 734, 3: 984}   # 1234 = 4*250 + 234

def test_max_template_id_is_62499():
    from_dict({"format": 1, "id": 62499, "blocks": []})
    with pytest.raises(TemplateError, match="id"):
        from_dict({"format": 1, "id": 62500, "blocks": []})

@pytest.mark.parametrize("covered", [None, 0, 1, 2, 3])
def test_any_three_markers_identify_the_template(covered):
    # template id 300 (pair values 1 and 50) next to template id 1 (pair values 0 and 1)
    ...  # render template 300 with one quiz block, optionally blank one marker square, scan
    assert scan(photo, {1: t1, 300: t300}).template_id == 300

def test_markers_from_two_templates_raise():
    # paste the bottom half of a template-2 sheet under the top half of a template-300 sheet
    with pytest.raises(ScanError, match="disagree"):
        scan(photo, {2: t2, 300: t300})
```

Build sheets with `render(t, 200)` and photos with `synth.photograph(img, rng, size=(2000, 2700))`
as in `tests/test_engine.py`. To cover a marker, fill its square on the rendered image with 255.

- [ ] **Step 2: Run** `.venv/bin/pytest tests/test_markers.py -v` → all FAIL.

- [ ] **Step 3: Implement.** `decode_marker(mid) = (mid // 250, mid % 250)`. In
  `identify_template`, collect values per pair (corners {0,1} → high, {2,3} → low); if the markers
  of one pair carry different values, raise `ScanError("markers disagree: ...")`; if a pair has no
  marker, raise `ScanError` as for too few markers; template id = `high * 250 + low`; unknown id →
  the existing "no known template" `ScanError`. `align` and `render` need no change beyond using
  `marker_ids()`.

- [ ] **Step 4: Run** `.venv/bin/pytest -q` → all pass (existing tests regenerate their sheets, so
  the new ids flow through).

- [ ] **Step 5: Commit** `feat(engine): 62,500 template ids encoded across marker pairs`

---

### Task 2: Name field on the sheet, and cropping it from a scan

**Files:**
- Modify: `engine/bubblelibre/template.py` (`Template` gets `name_box: Box | None = None`;
  `from_dict` reads optional `"name_field": {"x_mm", "y_mm", "w_mm", "h_mm"}`; `validate` rejects a
  bubble inside the name box)
- Modify: `engine/bubblelibre/render.py` (draw `Name:` at the left of the box and a writing line
  along its bottom edge)
- Modify: `engine/bubblelibre/scan.py` (add `crop_name`)
- Modify: `engine/templates/sample-quiz.json` (replace the `"Name: ____"` text with
  `"name_field": {"x_mm": 20, "y_mm": 28, "w_mm": 120, "h_mm": 10}`)
- Test: `engine/tests/test_name_field.py` (new)

**Interfaces:**
- Produces: `Template.name_box: Box | None`;
  `scan.crop_name(result: ScanResult, t: Template) -> np.ndarray | None` — grayscale crop of the
  aligned sheet at `PX_PER_MM`, `None` when the template has no name field; raises `ValueError` if
  the scan was made without `keep_aligned=True`.

- [ ] **Step 1: Write the failing tests**

```python
def test_name_field_loads_and_renders(t):            # t = sample-quiz with name_field
    assert (t.name_box.x, t.name_box.y, t.name_box.w, t.name_box.h) == (20, 28, 120, 10)

def test_crop_name_returns_the_written_name(t):
    # draw a black bar inside the name box on the rendered sheet, photograph, scan(keep_aligned=True)
    crop = crop_name(res, t)
    assert crop.shape == (80, 960)                     # 10 mm x 120 mm at 8 px/mm
    assert crop.mean() < 235                           # the ink is in the crop

def test_crop_name_none_without_field():
    assert crop_name(res_of_template_without_name_field, t_without) is None

def test_bubble_inside_name_field_rejected():
    with pytest.raises(TemplateError, match="name field"):
        from_dict({... "name_field": {"x_mm": 30, "y_mm": 60, "w_mm": 50, "h_mm": 10},
                   "blocks": [{"type": "options", "options": 4, "first": 1, "count": 1,
                               "x_mm": 40, "y_mm": 65}]})
```

- [ ] **Step 2: Run** `.venv/bin/pytest tests/test_name_field.py -v` → FAIL.
- [ ] **Step 3: Implement** the fields, rendering and `crop_name` as listed under Files.
- [ ] **Step 4: Run** `.venv/bin/pytest -q` → all pass.
- [ ] **Step 5: Commit** `feat(engine): name field on sheets and crop_name`

---

### Task 3: Automatic layout from a quiz spec

**Files:**
- Create: `engine/bubblelibre/layout.py`
- Create: `engine/sheets/20-abcd.json`, `engine/sheets/50-abcd.json`, `engine/sheets/10tf-20abcd.json`
  (ready-made quiz specs)
- Modify: `engine/bubblelibre/cli.py` (new `layout` subcommand)
- Test: `engine/tests/test_layout.py` (new)

**Interfaces:**
- Consumes: `template.from_dict` (Tasks 1–2 format, including `name_field`).
- Produces: `layout.layout_sheet(spec: dict) -> dict` (a template dict; always passes
  `from_dict`); `layout.LayoutError(TemplateError)`; CLI
  `bubblelibre layout SPEC.json OUT_TEMPLATE.json`.

**Quiz spec format:**

```json
{"id": 7, "name": "Math Quiz 3", "paper": "a4", "student_id_digits": 6,
 "sections": [
   {"type": "options", "options": 4, "count": 20},
   {"type": "true_false", "count": 10},
   {"type": "multi_select", "options": 5, "count": 5},
   {"type": "ordinal_scale", "min": 1, "max": 5, "count": 3},
   {"type": "numerical", "digits": 3},
   {"type": "matrix", "rows": ["Clear", "Fair"], "columns": [1, 2, 3, 4, 5]},
   {"type": "ranking", "items": ["Reading", "Math", "Science"]}]}
```

`paper` defaults to `"a4"`, `student_id_digits` to 6 (must be 4–12, else `LayoutError`).

**Layout rules (the decisions; the code is yours):**
- Bubble: diameter 4.5 mm, pitch x 6.5 mm, pitch y 6.0 mm. Markers: size 12 mm, margin 8 mm.
- Name field: `x 20, y 26, w = page width − 40, h 10`.
- Student ID block (`type: code`, `id: student_id`, `required: true`): first bubble at x 30,
  y 56. Questions start at `y_top = 56 + 9 * 6.0 + 14 = 124`.
  (shortcut: nothing is placed beside the ID block, which wastes some page space; upgrade if
  long quizzes stop fitting.)
- Questions are numbered 1, 2, 3… in section order; every question id is `q<n>`. A numerical,
  matrix or ranking section is one question and uses one number.
- Flow sections into columns from left to right, starting at x 20 (the left edge of row labels)
  and staying within x ≤ page width − 20 and y ≤ page height − 24.
- A count-based section (options, true_false, multi_select, ordinal_scale) may split across
  columns. Every chunk repeats its column headers; the title line is drawn only above the first
  chunk. A chunk needs `2.5 × 6.0` mm above its first row for the title and headers.
- numerical, matrix and ranking sections never split. Their height is their bubble rows plus
  `2.6 × 6.0` mm above (labels and write-in boxes).
- Row labels sit left of the first bubble: allow 9 mm for question numbers, and
  `1.8 mm × longest label + 3 mm` for matrix and ranking row labels.
- Column width = widest block in the column; the gap between columns is 8 mm.
- If a section does not fit, raise `LayoutError` naming the section's index and type.

- [ ] **Step 1: Write the failing tests**

```python
@pytest.mark.parametrize("sheet", ["20-abcd", "50-abcd", "10tf-20abcd"])
def test_ready_made_sheets_lay_out(sheet):
    t = from_dict(layout_sheet(json.load(open(SHEETS / f"{sheet}.json"))))
    assert t.question("student_id").shape == (10, 6)

def test_numbering_runs_across_sections():
    t = from_dict(layout_sheet(SPEC))                  # SPEC = the example above
    ids = [q.id for q in t.questions if q.id != "student_id"]
    assert ids == [f"q{n}" for n in range(1, 42)]      # 20+10+5+3 = 38, then 39, 40, 41

def test_student_id_digits_bounds():
    assert from_dict(layout_sheet({**SPEC, "student_id_digits": 12})).question("student_id").shape == (10, 12)
    for bad in (3, 13):
        with pytest.raises(LayoutError, match="student_id_digits"):
            layout_sheet({**SPEC, "student_id_digits": bad})

def test_letter_paper_fits_inside_page():
    t = from_dict(layout_sheet({**SPEC, "paper": "letter"}))
    pts = t.all_centers()
    assert pts[:, 0].max() < 215.9 - 20 and pts[:, 1].max() < 279.4 - 24

def test_too_many_questions_raises_layout_error():
    with pytest.raises(LayoutError, match="section 0"):
        layout_sheet({"id": 9, "sections": [{"type": "options", "options": 6, "count": 400}]})

def test_laid_out_sheet_scans_back(...):
    # render the SPEC layout at 200 dpi, fill with synth.fill, photograph, scan:
    # every unflagged response equals its label (same check as test_random_filled_photos_read_exactly)
```

- [ ] **Step 2: Run** `.venv/bin/pytest tests/test_layout.py -v` → FAIL.
- [ ] **Step 3: Implement** `layout_sheet`, `LayoutError`, the three ready-made specs (ids 1001,
  1002, 1003; "20 questions A–D", "50 questions A–D", "10 True/False + 20 A–D"), and the CLI
  subcommand.
- [ ] **Step 4: Run** `.venv/bin/pytest -q` → all pass, then
  `.venv/bin/bubblelibre layout sheets/50-abcd.json /tmp/t.json && .venv/bin/bubblelibre render /tmp/t.json /tmp/t.png`
  and look at the PNG: no overlaps, nothing in the marker corners.
- [ ] **Step 5: Commit** `feat(engine): automatic sheet layout from quiz specs`

---

### Task 4: Answer key from a scanned sheet, and honest scores

Independent of Tasks 1–3 (uses only `ScanResult`, `Template` and `grade`).

**Files:**
- Modify: `engine/bubblelibre/grade.py` (add `key_from_scan`; `Grade.score: float | None`;
  `Grade.status` property)
- Modify: `engine/bubblelibre/cli.py` (`cmd_scan`: JSON gets `"status"`; CSV gets a `status`
  column after `max_score`, and an empty score cell when the score is `None`; new
  `scan --make-key OUT.json` writes the key from the first photo and prints the questions to fix)
- Modify: `engine/tests/test_engine.py:175-179` (`test_grade_totals_and_review` now expects score
  `None`)
- Test: `engine/tests/test_key.py` (new)

**Interfaces:**
- Consumes: `ScanResult` (`responses`, `flags`, `flagged()`), `Template.questions`
  (`id`, `answer_type`).
- Produces: `grade.key_from_scan(result: ScanResult, t: Template) -> tuple[dict, list[str]]` →
  `(key, to_fix)`. `key = {"template_id": t.id, "questions": {qid: {...}}}`;
  `to_fix` = sorted ids of scored questions that are flagged or blank on the key sheet.
  `grade.grade(...)` keeps its signature; `Grade.score` is `None` when any flagged question is
  scored (not `record_only`); `Grade.status` is `"needs review"` then, else `"ok"`.

**Key rules:** skip `answer_type == "code"`; `matrix` and `ordinal_scale` →
`{"scoring": "record_only"}`; everything else → `{"answer": response}` with default exact
scoring. For a question in `to_fix`, store the flag's suggestion if there is one, else omit the
question from `key["questions"]`.

- [ ] **Step 1: Write the failing tests**

```python
def test_key_from_scan_builds_exact_key(t):
    # filled sheet: q1 "B", q31 ["A", "C"], q41 "125", r1 order, m1 marked
    key, to_fix = key_from_scan(scan(photo, t), t)
    assert key["questions"]["q1"] == {"answer": "B"}
    assert key["questions"]["q31"] == {"answer": ["A", "C"]}
    assert key["questions"]["m1"] == {"scoring": "record_only"}
    assert "student_id" not in key["questions"]

def test_key_from_scan_lists_unclear_questions(t):
    # q2 double-marked, q3 left blank on the key sheet
    key, to_fix = key_from_scan(scan(photo, t), t)
    assert {"q2", "q3"} <= set(to_fix)
    assert "q3" not in key["questions"]

def test_unchecked_flag_blanks_score():
    key = {"questions": {"q1": {"answer": "A"}, "q2": {"answer": "B"}}}
    g = grade({"q1": "A", "q2": None}, key, flagged={"q2"})
    assert g.score is None and g.status == "needs review" and g.max_score == 2.0

def test_record_only_flag_keeps_score():
    key = {"questions": {"q1": {"answer": "A"}, "m1": {"scoring": "record_only"}}}
    g = grade({"q1": "A", "m1": None}, key, flagged={"m1"})
    assert (g.score, g.status) == (1.0, "ok")

def test_student_id_keeps_leading_zeros(t):
    # fill student_id digits 0,0,4,2,1,7 on a sheet, scan
    assert scan(photo, t).responses["student_id"] == "004217"
```

- [ ] **Step 2: Run** `.venv/bin/pytest tests/test_key.py -v` → FAIL (except possibly the
  leading-zeros test, which pins existing behaviour).
- [ ] **Step 3: Implement** `key_from_scan`, `Grade.score`/`status`, the CLI changes, and update
  `test_grade_totals_and_review` to `assert g.score is None and g.max_score == 3.0`.
- [ ] **Step 4: Run** `.venv/bin/pytest -q` → all pass.
- [ ] **Step 5: Commit** `feat(engine): answer key from a scanned sheet; blank score while flags are unchecked`

---

### Task 5: Docs and the synthetic accuracy gate

**Files:**
- Modify: `engine/README.md` (layout command, `--make-key`, quiz spec format, new numbers)
- Modify: `GLOSSARY.md` (add **Quiz spec** and **Section**; note `Grade.status`)
- Modify: `docs/adr/0001-print-our-own-sheets.md` (marker id scheme: 62,500 ids, pairs)

- [ ] **Step 1: Run** the gate from `engine/`:
  `.venv/bin/bubblelibre synth templates/sample-quiz.json /tmp/s --count 40 --hard --ink mixed --realism hard --seed 1000 && .venv/bin/bubblelibre eval /tmp/s templates/sample-quiz.json`
  Expected: `"silent_errors": 0`. Repeat with a template made by
  `bubblelibre layout sheets/50-abcd.json` → `"silent_errors": 0`.
- [ ] **Step 2: Update the three docs** with the commands, formats and the measured numbers.
- [ ] **Step 3: Commit** `docs: engine v1 additions`
