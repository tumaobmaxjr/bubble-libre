import sys; sys.path[:0] = ['/home/max/orca/workspaces/bubble-libre/sheet-100/engine', '.']
import bubblelibre.layout as O, layout_new as N
from bubblelibre.template import TemplateError
KINDS = [("T/F", {"type": "true_false"}), ("A-C", {"type": "options", "options": 3}),
         ("A-D", {"type": "options", "options": 4}), ("A-E", {"type": "options", "options": 5})]
def cap(mod, paper, digits, sec):
    lo, hi = 0, 300
    while lo < hi:
        mid = (lo + hi + 1) // 2
        try: mod.layout_sheet({"id": 1, "paper": paper, "student_id_digits": digits, "sections": [{**sec, "count": mid}]}); lo = mid
        except TemplateError: hi = mid - 1
    return lo
for paper in ("a4", "letter"):
    print(paper)
    for d in (4, 6, 8, 10, 12):
        print(f"  {d:2}", "  ".join(f"{k} {cap(O,paper,d,s):3}->{cap(N,paper,d,s):3}" for k, s in KINDS))
# same bytes for everything that fits today
import json, random
r = random.Random(1); same = 0
for _ in range(400):
    paper = r.choice(["a4","letter"]); d = r.choice(range(4,13)); k, s = r.choice(KINDS)
    c = r.randint(1, cap(O, paper, d, s))
    spec = {"id": 7, "paper": paper, "student_id_digits": d, "sections": [{**s, "count": c}]}
    assert json.dumps(O.layout_sheet(spec)) == json.dumps(N.layout_sheet(spec)); same += 1
print("identical", same)
