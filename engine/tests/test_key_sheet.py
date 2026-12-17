"""A printed key sheet is known by the solid square on its Name line and read without a Student ID."""

import json

import cv2
import numpy as np
import pytest

from bubblelibre.cli import main
from bubblelibre.layout import layout_sheet
from bubblelibre.render import render
from bubblelibre.scan import ScanError, preview_gate, scan, without_id
from bubblelibre.template import from_dict

PPM = 8


def sheet(per_page=1, count=50, digits=6):
    spec = {"id": 1300, "name": "Math", "student_id_digits": digits,
            "sections": [{"type": "options", "options": 4, "count": count}]}
    if per_page > 1:
        spec["per_page"] = per_page
    return from_dict(layout_sheet(spec))


def shade(img, t, key):
    for qid, letter in key.items():
        x, y = t.question(qid).centers[0, "ABCD".index(letter)] * PPM
        cv2.circle(img, (int(x), int(y)), int(t.bubble_d_mm / 2 * PPM * 0.95), 50, -1)


def photo(img):
    """In perspective, curled a little, lit from one side."""
    h, w = img.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    g = cv2.remap(img.astype(np.float32), xx, yy + PPM * np.sin(xx / w * np.pi), cv2.INTER_LINEAR, borderValue=255)
    src = np.float32([[0, 0], [w, 0], [w, h], [0, h]])
    dst = src + 80 + np.float32([[12, 4], [-9, 14], [6, -8], [-4, 10]])
    out = cv2.warpPerspective(g, cv2.getPerspectiveTransform(src, dst), (w + 160, h + 160), borderValue=90)
    out = cv2.GaussianBlur(out, (0, 0), 1.2) * np.linspace(0.65, 0.95, w + 160)[None, :]
    return np.clip(out + np.random.default_rng(3).normal(0, 4, out.shape), 0, 255).astype(np.uint8)


def key_image(t):
    img = render(without_id(t), dpi=PPM * 25.4)
    b = t.name_box
    p0 = np.array([b.x, b.y + b.h / 2 - 2.25]) * PPM
    cv2.rectangle(img, p0.astype(int).tolist(), (p0 + 4.5 * PPM).astype(int).tolist(), 0, -1)
    cv2.putText(img, "KEY SHEET", (int((b.x + 7) * PPM), int((b.y + 7) * PPM)), 0, 1.6, 0, 4)
    return img


@pytest.mark.parametrize("per_page,count,digits", [(1, 10, 6), (1, 50, 12), (1, 100, 6), (2, 20, 6)])
def test_key_sheet_reads_without_an_id(per_page, count, digits):
    t = sheet(per_page, count, digits)
    img = key_image(t)
    key = {f"q{n}": "ABCD"[n * 7 % 4] for n in range(1, count + 1)}
    shade(img, t, key)
    image = photo(img)
    res = scan(image, t)
    assert res.key_sheet and res.to_dict()["key_sheet"]
    assert res.responses == key
    assert res.flags == []
    assert preview_gate(image, t)


@pytest.mark.parametrize("per_page,count", [(1, 50), (2, 20)])
@pytest.mark.parametrize("name,size,thick", [("Maria", 1.8, 4), ("MMWW", 2.2, 9), ("MWMW", 1.2, 9)])
def test_a_student_sheet_is_not_a_key_sheet(per_page, count, name, size, thick):
    t = sheet(per_page, count)
    img = render(t, dpi=PPM * 25.4)
    b = t.name_box  # right over the caption; the last is as solid as the square
    cv2.putText(img, name, (int(b.x * PPM), int((b.y + 8) * PPM)), 0, size, 0, thick)
    image = photo(img)
    res = scan(image, t)
    assert not res.key_sheet and "student_id" in res.responses and "key_sheet" not in res.to_dict()
    assert preview_gate(image, t)


@pytest.mark.parametrize("name,size,thick", [("Maria", 1.8, 4), ("MMWW", 2.2, 9), ("MWMW", 1.2, 9)])
def test_a_student_sheet_with_a_hidden_id_is_not_a_key_sheet(name, size, thick):
    t = sheet(count=10)
    img = render(t, dpi=PPM * 25.4)
    b = t.name_box
    cv2.putText(img, name, (int(b.x * PPM), int((b.y + 8) * PPM)), 0, size, 0, thick)
    img[int(37 * PPM) : int(114 * PPM), int(18 * PPM) : int(70 * PPM)] = 255  # under a slip of paper
    try:
        assert not scan(photo(img), t).key_sheet
    except ScanError:
        pass  # refused: the teacher takes it again


def test_the_tools_take_a_key_sheet(tmp_path):
    t = sheet(count=10)
    cv2.imwrite(str(tmp_path / "key.png"), photo(key_image(t)))
    (tmp_path / "t.json").write_text(json.dumps(layout_sheet(
        {"id": 1300, "name": "Math", "sections": [{"type": "options", "options": 4, "count": 10}]})))
    assert main(["scan", str(tmp_path / "t.json"), str(tmp_path / "key.png"), "--csv", str(tmp_path / "o.csv"),
                 "--debug", str(tmp_path / "d")]) == 0
    assert "student_id" in (tmp_path / "o.csv").read_text()


def test_without_id_moves_nothing():
    t = sheet(digits=12)
    k = without_id(t)
    assert [q.id for q in k.questions] == [q.id for q in t.questions if q.id != "student_id"]
    assert all((k.question(q.id).centers == t.question(q.id).centers).all() for q in k.questions)
    assert k.boxes == [] and not any(x.text == "Student ID" for x in k.texts)
    numbers = {q.label for q in k.questions}
    assert numbers <= {x.text for x in k.texts}
