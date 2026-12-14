"""Write app/test/fixtures/grade.json: grading cases computed by the Python reference engine."""
import json
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]

from bubblelibre import load, scan
from bubblelibre.grade import grade, key_from_scan, score_question
from bubblelibre.render import render
from bubblelibre.synth import draw_mark, photograph

DPI = 200
t = load(ROOT / "templates" / "sample-quiz.json")

# (response, key) cases of test_engine.py::test_scoring_rules plus extra edges
SCORE_CASES = [
    ("B", {"answer": "B"}), ("C", {"answer": "B"}), (None, {"answer": "B"}),
    (["A", "C"], {"answer": ["A", "C"], "scoring": "partial"}),
    (["A"], {"answer": ["A", "C"], "scoring": "partial"}),
    (["A", "B"], {"answer": ["A", "C"], "scoring": "partial"}),
    (["C", "A"], {"answer": ["A", "C"]}),
    ("124", {"answer": "125", "scoring": "tolerance", "tolerance": 2}),
    ("120", {"answer": "125", "scoring": "tolerance", "tolerance": 2}),
    (["a", "b", "d", "c"], {"answer": ["a", "b", "c", "d"], "scoring": "per_position"}),
    ("3", {"scoring": "record_only"}),
    ("x", {"answer": "125", "scoring": "tolerance", "tolerance": 2}),
    (["a"], {"answer": ["a", "b"], "scoring": "per_position"}),
    ("B", {"answer": ["A", "C"]}),
    ("042", {"answer": "42"}), ("42", {"answer": "0042"}), ("043", {"answer": "42"}),
    ("C", {"answer": ["A", "C"], "scoring": "any_of"}), ("B", {"answer": ["A", "C"], "scoring": "any_of"}),
    (None, {"answer": ["A", "C"], "scoring": "any_of"}),
    (None, {"scoring": "everyone"}), ("B", {"scoring": "everyone"}), (["A", "B"], {"scoring": "everyone"}),
    (["A", "C"], {"answer": ["A", "B"], "scoring": "partial_right"}),
    (["A", "B", "C", "D"], {"answer": ["A", "B"], "scoring": "partial_right"}),
    (None, {"answer": ["A", "B"], "scoring": "partial_right"}),
    (["A", "C"], {"answer": ["A", "B"], "scoring": "partial_letters", "options": 4}),
    (["A"], {"answer": ["A", "B"], "scoring": "partial_letters", "options": 4}),
    (["A", "B", "C", "D"], {"answer": ["A", "B"], "scoring": "partial_letters", "options": 4}),
    ([], {"answer": ["A", "B"], "scoring": "partial_letters", "options": 4}),
    (None, {"answer": ["A", "B"], "scoring": "partial_letters", "options": 4}),
]


def grade_case(responses, key, flagged):
    g = grade(responses, key, set(flagged))
    return {"responses": responses, "key": key, "flagged": sorted(flagged),
            "score": g.score, "max_score": g.max_score, "status": g.status}


def photo_of(marks):
    rng = np.random.default_rng(0)
    img = render(t, DPI)
    for (qid, r, c) in marks:
        draw_mark(img, t.question(qid).centers[r, c], t, DPI, "pencil", rng)
    return photograph(img, rng, size=(2000, 2700))


def key_case(marks):
    res = scan(photo_of(marks), t)
    key, to_fix = key_from_scan(res, t)
    return {
        "outcome": {"responses": res.responses,
                    "flags": [f.to_dict() for f in res.flags]},
        "key": key, "to_fix": to_fix,
    }


k1 = {"questions": {"q1": {"answer": "A"}, "q2": {"answer": "B"}}}
k2 = {"questions": {"q1": {"answer": "A"}, "m1": {"scoring": "record_only"}}}
k3 = {"questions": {"q1": {"answer": "A"}, "q2": {"answer": "B", "points": 2}, "m1": {"scoring": "record_only"}}}
out = {
    "score": [{"response": r, "key": k, "expected": score_question(r, k)} for r, k in SCORE_CASES],
    "grade": [
        grade_case({"q1": "A", "q2": None}, k1, ["q2"]),
        grade_case({"q1": "A", "m1": None}, k2, ["m1"]),
        grade_case({"q1": "A", "q2": "C", "m1": ["1", "2"]}, k3, ["q2"]),
        grade_case({"q1": "A", "q2": "B"}, k1, []),
        grade_case({"q1": "A", "zz": "B"}, k1, []),  # question missing from the key: recorded only
        grade_case({"q1": None}, {"questions": {"q1": {"scoring": "everyone", "points": 2}}}, ["q1"]),
        grade_case({"q1": "C"}, {"questions": {"q1": {"answer": ["A", "C"], "scoring": "any_of", "points": 2}}}, []),
    ],
    "template_questions": [{"id": q.id, "answer_type": q.answer_type} for q in t.questions],
    "template_id": t.id,
    "key_from_scan": [
        key_case([("q1", 0, 1), ("q31", 0, 0), ("q31", 0, 2)]),
        key_case([("q1", 0, 1), ("q2", 0, 0), ("q2", 0, 1)]),
    ],
}
dest = ROOT.parent / "app" / "test" / "fixtures" / "grade.json"
dest.parent.mkdir(parents=True, exist_ok=True)
dest.write_text(json.dumps(out, indent=1))
print("wrote", dest)
