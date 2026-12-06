"""Before/after sheet renders with the engine's render path; the side panel (printed by the app, not the engine) is
drawn here at the app's coordinates (pdf.dart panelX/panelTop) so the board shows where it goes."""
import sys; sys.path[:0] = ['/home/max/orca/workspaces/bubble-libre/sheet-100/engine', '.']
import cv2, numpy as np
import bubblelibre.layout as O, layout_new as N
from bubblelibre.template import from_dict
from bubblelibre.render import render, _put
import os; DPI = int(os.environ.get("DPI", 150)); ppm = DPI / 25.4; px = lambda v: int(round(v * ppm))
OUT = sys.argv[1]

def panel(img, t, top_band, note):
    idc = [q for q in t.questions if q.id == "student_id"][0]
    x0 = max(86.0, idc.centers[..., 0].max() + 8); right = t.width_mm - 20
    y = 37.0 if top_band else 42.0
    if note:
        lines = note
        pitch = 2.9 if top_band else 4.8
        h = len(lines) * pitch
        cv2.rectangle(img, (px(x0), px(y)), (px(x0 + .53), px(y + h)), 0, -1)
        for i, l in enumerate(lines):
            _put(img, l, px(x0 + 2.65), px(y + pitch * i + pitch / 2), (2.0 if top_band else 2.4) * ppm, "left", 40)
        y += h + (.2 if top_band else 3.5)
    _put(img, "MARK", px(x0), px(y + 2.5), 2.2 * ppm, "left", 90)
    x = x0 + 12.2
    for i in range(5):
        c = (px(x + 2.25), px(y + 2.5))
        cv2.circle(img, c, px(2.25), 0, 1, cv2.LINE_AA)
        if i == 0: cv2.circle(img, c, px(2.0), 0, -1, cv2.LINE_AA)
        x += 4.5 + .8 + 3.7 + 3.2
    if not top_band:
        _put(img, "Dark pencil - one per row", px(x0), px(y + 5 + 3.4), 2.2 * ppm, "left", 90)
        y += 10
    else:
        y += 4.8
    return y

def sheet(mod, spec, name, note):
    d = mod.layout_sheet(spec); t = from_dict(d)
    img = cv2.cvtColor(render(t, DPI), cv2.COLOR_GRAY2BGR)
    beside = any(b["type"] != "code" and b["y_mm"] < 124 for b in d["blocks"])
    bottom = panel(img, t, beside, note)
    n = sum(b.get("count", 1) for b in d["blocks"][1:])
    cv2.imwrite(f"{OUT}/{name}.png", img)
    return n, beside, bottom

LONG = ["Shade one bubble per question with a dark pencil. Erase", "cleanly. Write your ID number in the boxes and shade it.", "No phones. You have 60 minutes."]
SHORT = ["Shade one bubble per row. Dark pencil only. 60 minutes."]
AD = {"type": "options", "options": 4}
for mod, spec, name, note in [
    (O, {"id": 4821, "name": "Grade 10 Science - Quarter exam", "student_id_digits": 6, "sections": [{**AD, "count": 88}]}, "before_a4_88_abcd_6d", LONG),
    (N, {"id": 4821, "name": "Grade 10 Science - Quarter exam", "student_id_digits": 6, "sections": [{**AD, "count": 100}]}, "after_a4_100_abcd_6d", SHORT),
    (N, {"id": 4822, "name": "Grade 10 Science - Quarter exam", "student_id_digits": 12, "sections": [{**AD, "count": 100}]}, "after_a4_100_abcd_12d", SHORT),
    (N, {"id": 4823, "name": "Grade 9 English - Long test", "student_id_digits": 6, "sections": [{"type": "options", "options": 5, "count": 78}]}, "after_a4_78_abcde_6d", None),
    (N, {"id": 4824, "name": "Grade 10 Science - Quarter exam", "paper": "letter", "student_id_digits": 8, "sections": [{**AD, "count": 100}]}, "after_letter_100_abcd_8d", SHORT),
    (N, {"id": 4825, "name": "Grade 8 Math - Summative", "student_id_digits": 6, "sections": [{"type": "true_false", "count": 20}, {**AD, "count": 60}, {"type": "numerical", "digits": 3}, {"type": "numerical", "digits": 3}]}, "after_a4_mixed_6d", SHORT),
]:
    print(name, sheet(mod, spec, name, note))
