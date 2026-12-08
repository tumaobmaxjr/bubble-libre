import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import size_eval  # noqa: E402


def test_photo_has_the_camera_size():
    _, photo = size_eval.photo_of(size_eval.templates()["half"], 1, 0, 2160)
    assert photo.shape == (3840, 2160, 3)


def test_small_run_has_no_silent_error():
    report = size_eval.run(width=1080, n=2, jobs=1)
    assert report["photos"] == 8 and report["silent_errors"] == 0


def test_a_four_three_photo():
    t = size_eval.templates()["20q"]
    _, photo = size_eval.photo_of(t, 1, 0, 720, 4 / 3)
    assert photo.shape == (960, 720, 3)


def test_sharp_photo_of_a_curled_page_does_not_flag_the_id_grid():
    """One shift for the whole 10x6 grid left its outer rows and columns off the printed outlines, which a sharp
    photo shows in the ring band as circles (2026-12-08)."""
    from bubblelibre.scan import scan
    t = size_eval.templates()["half"]
    filled, photo = size_eval.photo_of(t, 1, 2, 3072, 4 / 3)
    res = scan(photo, t)
    assert "student_id" not in res.flagged()
    assert res.responses["student_id"] == filled.labels["student_id"]


def test_cache_reruns_only_when_the_engine_or_args_change(tmp_path):
    engine = tmp_path / "bubblelibre" / "scan.py"
    engine.parent.mkdir()
    engine.write_text("a = 1")
    calls = []

    def go(args, **kw):
        return size_eval.cached(args, lambda: calls.append(1) or f"run {len(calls)}", root=tmp_path, **kw)

    assert go({"n": 5}) == go({"n": 5}) == "run 1"
    assert go({"n": 6}) == "run 2"
    engine.write_text("a = 2")
    assert go({"n": 5}) == "run 3"
    assert go({"n": 5}, use=False) == "run 4"
    assert go({"n": 5}) == "run 4"
