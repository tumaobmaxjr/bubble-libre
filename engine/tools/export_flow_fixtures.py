"""Write the flow test's photos: app/integration_test/fixtures/flow-<student>.jpg + flow.json.

Run from engine/: .venv/bin/python tools/export_flow_fixtures.py

The flow test (app/integration_test/flow_test.dart) makes "Math Quiz 3" with New quiz's defaults
(20 questions, A to D) as the first quiz of an empty database (template id 1, letter paper in the
test's en_US locale), then scans three sheets with the real phone engine. This lays out the same sheet,
fills it like the test's story and checks the reference engine reads each photo exactly as the test
asserts. flow.json holds the template (the test fails loudly if the app's layout differs) and the
reference results.
"""

from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np

from bubblelibre.layout import layout_sheet
from bubblelibre.scan import ScanError, scan
from bubblelibre.synth import draw_mark, photograph
from bubblelibre.render import render
from bubblelibre.template import from_dict

ENGINE = Path(__file__).resolve().parent.parent
OUT = ENGINE.parent / "app" / "integration_test" / "fixtures"
SEED, DPI, SIZE, QUALITY = 3000, 200, (1125, 1500), 85
MAX_BYTES = 1536 * 1024
KEY = "ABCD"  # q1 A, q2 B, q3 C, q4 D, q5 A ...


def answer(q: int) -> str:
    return KEY[(q - 1) % 4]


def wrong(q: int) -> str:
    return "B" if answer(q) == "A" else "A"


# student -> (Student ID written, wrong answers on q1..qN, (question, erased mark, real mark) or None)
SHEETS = {
    "ana": ("004217", 0, None),
    "ben": ("004218", 1, ("q7", "A", "C")),  # meant C; A rubbed out next to it
    "carla": ("004291", 5, None),  # wrote her ID wrong
}


def expected(sid: str, n_wrong: int, erased) -> tuple[dict, list]:
    responses = {"student_id": sid, **{f"q{q}": wrong(q) if q <= n_wrong else answer(q) for q in range(1, 21)}}
    flags = []
    if erased:
        q, gone, real = erased
        responses[q] = None
        flags = [{"question": q, "reason": "erased", "suggestion": real}]
    return responses, flags


def main() -> None:
    spec = json.loads((ENGINE / "sheets" / "20-abcd.json").read_text())
    template = layout_sheet({"name": "Math Quiz 3", "paper": "letter", "student_id_digits": 6,
                             "sections": spec["sections"], "id": 1})
    t = from_dict(template)
    rng = np.random.default_rng(SEED)
    OUT.mkdir(parents=True, exist_ok=True)
    reads, problems = {}, []
    for student, (sid, n_wrong, erased) in SHEETS.items():
        responses, flags = expected(sid, n_wrong, erased)
        img = render(t, DPI)
        sid_q = t.question("student_id")
        for col, digit in enumerate(sid):
            draw_mark(img, sid_q.centers[sid_q.row_labels.index(digit), col], t, DPI, "pencil", rng)
        for q in range(1, 21):
            qq = t.question(f"q{q}")
            mark = erased[2] if erased and erased[0] == f"q{q}" else responses[f"q{q}"]
            draw_mark(img, qq.centers[0, qq.col_labels.index(mark)], t, DPI, "pencil", rng)
            if erased and erased[0] == f"q{q}":
                draw_mark(img, qq.centers[0, qq.col_labels.index(erased[1])], t, DPI, "erased", rng)
        photo = photograph(img, rng, size=SIZE, rotate180=False)
        ok, buf = cv2.imencode(".jpg", cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY), [cv2.IMWRITE_JPEG_QUALITY, QUALITY])
        assert ok
        jpeg = buf.tobytes()
        try:
            got = scan(cv2.imdecode(np.frombuffer(jpeg, np.uint8), cv2.IMREAD_GRAYSCALE), t).to_dict()
        except ScanError as e:
            problems.append(f"{student}: refused: {e}")
            continue
        got_flags = [{k: f[k] for k in ("question", "reason", "suggestion")} for f in got["flags"]]
        if got["responses"] != responses or got_flags != flags:
            problems.append(f"{student}: read {got['responses']} {got_flags}, want {responses} {flags}")
        (OUT / f"flow-{student}.jpg").write_bytes(jpeg)
        reads[student] = got
        print(f"flow-{student}: {len(jpeg) / 1e3:.0f} kB, {len(got['flags'])} flags")
    if problems:
        raise SystemExit("the reference does not read the flow photos as the flow test asserts:\n" + "\n".join(problems))
    (OUT / "flow.json").write_text(json.dumps({"template": template, "reads": reads}, indent=1) + "\n")
    total = sum(f.stat().st_size for f in OUT.iterdir())
    print(f"{total / 1e6:.2f} MB in {OUT}")
    if total > MAX_BYTES:
        raise SystemExit("flow fixtures are over 1.5 MB")


if __name__ == "__main__":
    main()
