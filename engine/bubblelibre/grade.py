"""Answer keys and scoring rules.

Answer key JSON:

    {
      "template_id": 1,
      "version": "A",
      "questions": {
        "q1":  {"answer": "B"},
        "q31": {"answer": ["A", "C"], "scoring": "partial", "points": 2},
        "q41": {"answer": "125", "scoring": "tolerance", "tolerance": 2},
        "r1":  {"answer": ["Math", "Reading", "Science", "Writing"], "scoring": "per_position"},
        "m1":  {"scoring": "record_only"}
      }
    }

Questions missing from the key are recorded only.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

SCORING_RULES = ("exact", "partial", "tolerance", "per_position", "record_only",
                 "any_of", "everyone", "partial_right", "partial_letters")


@dataclass
class QuestionScore:
    question_id: str
    response: Any
    points: float
    max_points: float
    needs_review: bool


@dataclass
class Grade:
    score: float | None  # None while a flag on a scored question is unchecked
    max_score: float
    questions: list[QuestionScore]

    @property
    def needs_review(self) -> bool:
        return any(q.needs_review for q in self.questions)

    @property
    def status(self) -> str:
        return "needs review" if self.score is None else "ok"


def load_key(path: str | Path) -> dict:
    with open(path) as f:
        key = json.load(f)
    for qid, k in key.get("questions", {}).items():
        rule = k.get("scoring", "exact")
        if rule not in SCORING_RULES:
            raise ValueError(f"{qid}: unknown scoring rule {rule!r}")
    return key


def _digits(v: Any) -> bool:
    return isinstance(v, str) and re.fullmatch(r"[0-9]+", v) is not None


def score_question(response: Any, k: dict) -> float:
    """Fraction of the question's points earned, in [0, 1]."""
    rule = k.get("scoring", "exact")
    answer = k.get("answer")
    if rule == "everyone":  # a thrown-out item: full points, blank included
        return 1.0
    if response is None or rule == "record_only":
        return 0.0
    if rule == "any_of":
        return float(response in answer)
    if rule == "partial_right":
        return len(set(response) & set(answer)) / len(set(answer))
    if rule == "partial_letters":  # each letter judged: a right one shaded, a wrong one left blank
        if not response:
            return 0.0
        chosen, correct, n = set(response), set(answer), int(k["options"])
        return (len(chosen & correct) + n - len(chosen | correct)) / n
    if rule == "exact":
        if isinstance(answer, list):
            return float(sorted(response) == sorted(answer)) if isinstance(response, list) else 0.0
        if _digits(response) and _digits(answer):  # a number: "042" == "42"
            return float(int(response) == int(answer))
        return float(response == answer)
    if rule == "partial":
        correct, chosen = set(answer), set(response)
        return max(0.0, (len(chosen & correct) - len(chosen - correct)) / len(correct))
    if rule == "tolerance":
        try:
            return float(abs(float(response) - float(answer)) <= float(k.get("tolerance", 0)))
        except ValueError:
            return 0.0
    if rule == "per_position":
        if not isinstance(response, list) or len(response) != len(answer):
            return 0.0
        return sum(a == b for a, b in zip(response, answer)) / len(answer)
    raise ValueError(rule)


def grade(responses: dict[str, Any], key: dict, flagged: set[str] = frozenset()) -> Grade:
    out, total, maximum, unchecked = [], 0.0, 0.0, False
    for qid, response in responses.items():
        k = key.get("questions", {}).get(qid, {"scoring": "record_only"})
        rule = k.get("scoring", "exact")
        pts = float(k.get("points", 1)) if rule != "record_only" else 0.0
        earned = score_question(response, k) * pts
        out.append(QuestionScore(qid, response, earned, pts, qid in flagged))
        total += earned
        maximum += pts
        unchecked |= qid in flagged and rule not in ("record_only", "everyone")
    return Grade(None if unchecked else total, maximum, out)


def key_from_scan(result, t) -> tuple[dict, list[str]]:
    """Build an answer key from a scanned key sheet.

    Returns (key, to_fix): to_fix lists scored questions that are flagged or blank, for the
    teacher to fix. A flagged question keeps the engine's suggestion; a blank one is left out.
    """
    flagged = {f.question_id: f for f in result.flags}
    questions, to_fix = {}, []
    for q in t.questions:
        if q.answer_type == "code":
            continue
        if q.answer_type in ("matrix", "ordinal_scale"):
            questions[q.id] = {"scoring": "record_only"}
            continue
        r = result.responses.get(q.id)
        if q.id in flagged:
            r = flagged[q.id].suggestion
            to_fix.append(q.id)
        elif r in (None, "", []):
            r = None
            to_fix.append(q.id)
        if r not in (None, "", []):
            questions[q.id] = {"answer": r}
    return {"template_id": t.id, "questions": questions}, sorted(to_fix)
