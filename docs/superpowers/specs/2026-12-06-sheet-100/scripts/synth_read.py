import sys, json, time; sys.path[:0] = ['/home/max/orca/workspaces/bubble-libre/sheet-100/engine', '.']
import numpy as np
import bubblelibre.layout as O, layout_new as N
from bubblelibre import render as rendering
from bubblelibre.evaluate import Report, evaluate_one
from bubblelibre.scan import ScanError, scan
from bubblelibre.synth import fill, photograph
from bubblelibre.template import from_dict
DPI, PHOTO = 200, (2000, 1500)
n = int(sys.argv[1])
AD = {"type": "options", "options": 4}
cases = {"before 88 A-D 6d": (O, {"id": 4821, "student_id_digits": 6, "sections": [{**AD, "count": 88}]}),
         "after 100 A-D 6d": (N, {"id": 4821, "student_id_digits": 6, "sections": [{**AD, "count": 100}]}),
         "after 100 A-D 12d": (N, {"id": 4822, "student_id_digits": 12, "sections": [{**AD, "count": 100}]})}
out = {}
for name, (mod, spec) in cases.items():
    t0 = time.time(); t = from_dict(mod.layout_sheet(spec)); rep = Report(); fits = []
    for k in range(n):
        rng = np.random.default_rng([1, k])
        f = fill(t, rng, dpi=DPI, hard=True)
        photo = photograph(f.image, rng, size=PHOTO, realism="hard", dpi=DPI)
        rep.photos += 1
        try:
            res = scan(photo, t)
        except ScanError:
            rep.unreadable.append(str(k)); continue
        fits.append(res.marker_fit_mm)
        evaluate_one(rep, str(k), res, {"responses": f.labels, "expect_flags": f.expect_flags})
    d = rep.to_dict()
    out[name] = {k: d[k] for k in ("silent_errors", "flag_rate", "read_rate")} | {"photos": n, "marker_fit_max": round(max(fits), 2), "marker_fit_median": round(float(np.median(fits)), 2), "s": round(time.time() - t0)}
    print(name, out[name], flush=True)
json.dump(out, open("synth_read.json", "w"), indent=1)
