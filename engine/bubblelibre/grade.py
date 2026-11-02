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
from dataclasses import dataclass
from pathlib import Path
from typing import Any

SCORING_RULES = ("exact", "partial", "tolerance", "per_position", "record_only")


@dataclass
class QuestionScore:
    question_id: str
    response: Any
    points: float
    max_points: float
    needs_review: bool


@dataclass
class Grade:
    score: float
    max_score: float
    questions: list[QuestionScore]

    @property
    def needs_review(self) -> bool:
        return any(q.needs_review for q in self.questions)


def load_key(path: str | Path) -> dict:
    with open(path) as f:
        key = json.load(f)
    for qid, k in key.get("questions", {}).items():
        rule = k.get("scoring", "exact")
        if rule not in SCORING_RULES:
            raise ValueError(f"{qid}: unknown scoring rule {rule!r}")
    return key


def score_question(response: Any, k: dict) -> float:
    """Fraction of the question's points earned, in [0, 1]."""
    rule = k.get("scoring", "exact")
    answer = k.get("answer")
    if response is None or rule == "record_only":
        return 0.0
    if rule == "exact":
        if isinstance(answer, list):
            return float(sorted(response) == sorted(answer)) if isinstance(response, list) else 0.0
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
    out, total, maximum = [], 0.0, 0.0
    for qid, response in responses.items():
        k = key.get("questions", {}).get(qid, {"scoring": "record_only"})
        rule = k.get("scoring", "exact")
        pts = float(k.get("points", 1)) if rule != "record_only" else 0.0
        earned = score_question(response, k) * pts
        out.append(QuestionScore(qid, response, earned, pts, qid in flagged))
        total += earned
        maximum += pts
    return Grade(total, maximum, out)
