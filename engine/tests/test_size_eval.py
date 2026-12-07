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
