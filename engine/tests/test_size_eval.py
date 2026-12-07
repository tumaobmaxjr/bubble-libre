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
