"""Letters-in-bubbles A/B, synthetic round (spec "Letters and digits inside bubbles: the A/B test", step 1)."""

import importlib.util
from pathlib import Path

ENGINE = Path(__file__).parent.parent
_spec = importlib.util.spec_from_file_location("letters_ab", ENGINE / "tools" / "letters_ab.py")
letters_ab = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(letters_ab)

METRICS = {"silent_errors", "flag_rate", "read_rate", "empty_spread"}


def test_letters_ab_runs_small():
    out = letters_ab.run(5, 0)
    assert set(out) == {"A", "B0.35", "B0.55"}
    for row in out.values():
        assert METRICS <= set(row)
        assert row["empty_spread"] > 0
    assert out["A"]["labels"] == out["B0.35"]["labels"] == out["B0.55"]["labels"]  # same fill plans
    assert len(out["A"]["labels"]) == 5
