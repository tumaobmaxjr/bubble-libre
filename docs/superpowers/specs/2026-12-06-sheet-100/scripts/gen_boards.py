"""Writes Sheet100.dc.html and Sheet100Dark.dc.html (house board format) from one source."""
import json, sys
from pathlib import Path

D = Path("/home/max/orca/workspaces/bubble-libre/sheet-100/docs/superpowers/specs/2026-12-06-sheet-100")
H = int(sys.argv[1]) if len(sys.argv) > 1 else 4000
LIGHT = dict(bg="#FBFBF8", ink="#1B1E21", muted="#5A5F65", line="#C9CCD0", soft="#F2F3F0", rule="#E3E5E1", ok="#1F6E45", warn="#9A5B00")
DARK = dict(bg="#151718", ink="#F2F1EC", muted="#A3A7AB", line="#45494D", soft="#24272A", rule="#2A2D30", ok="#74D49B", warn="#F0B860")

CAP = {  # layout_sheet capacity, one section, before -> after (scratch prototype of the plan's Task 1)
    "A4": {4: [(132, 180), (110, 146), (88, 112), (66, 90)], 6: [(132, 180), (110, 146), (88, 112), (66, 78)],
           8: [(132, 168), (110, 134), (88, 112), (66, 78)], 10: [(132, 168), (110, 134), (88, 100), (66, 78)],
           12: [(132, 156), (110, 134), (88, 100), (66, 66)]},
    "Letter": {4: [(120, 168), (100, 136), (80, 104), (80, 116)], 6: [(120, 168), (100, 136), (80, 104), (80, 104)],
               8: [(120, 156), (100, 124), (80, 104), (80, 104)], 10: [(120, 156), (100, 124), (80, 92), (80, 104)],
               12: [(120, 144), (100, 124), (80, 92), (80, 92)]},
}
try:
    SYN = json.loads(Path(__file__).with_name("synth_read.json").read_text())
except FileNotFoundError:
    SYN = {}


def board(c, dark):
    sfx = "_dark" if dark else ""
    F = "font-family: 'Atkinson Hyperlegible Next', system-ui, sans-serif"

    def h(text, top=30):
        return (f'<div style="padding: {top}px 28px 10px"><div style="font-size: 13px; font-weight: 700; letter-spacing: 0.06em; '
                f'text-transform: uppercase; color: {c["muted"]}">{text}</div></div>')

    def p(text):
        return f'<div style="padding: 0 28px; font-size: 14px; color: {c["muted"]}; line-height: 1.5; margin-top: 8px">{text}</div>'

    def sheet(src, cap, alt, dashed=False):
        return (f'<figure style="margin: 0; flex: 1"><div style="border: 1px {"dashed" if dashed else "solid"} {c["line"]}; border-radius: 10px; '
                f'overflow: hidden; background: #FFFFFF"><img src="{src}" alt="{alt}" style="display: block; width: 100%; height: auto"></div>'
                f'<figcaption style="font-size: 13px; color: {c["muted"]}; line-height: 1.4; margin-top: 8px">{cap}</figcaption></figure>')

    def row(*figs):
        return f'<div style="display: flex; gap: 20px; padding: 0 28px">{"".join(figs)}</div>'

    def pills(labels, sel, off=(), size=16):
        out = []
        for l in labels:
            on = l == sel
            st = f"background: {c['ink']}; color: {c['bg']};" if on else f"color: {c['ink']};"
            if l in off:
                st += " opacity: .4;"
            out.append(f'<span role="radio" aria-checked="{"true" if on else "false"}"{" aria-disabled=\"true\"" if l in off else ""} '
                       f'style="flex: 1; min-height: 48px; border-radius: 999px; display: flex; align-items: center; justify-content: center; '
                       f'font-size: {size}px; font-weight: 800; {st}">{l}</span>')
        return (f'<div role="radiogroup" style="display: flex; gap: 4px; padding: 4px; border-radius: 999px; background: {c["soft"]}">'
                + "".join(out) + "</div>")

    def label(t):
        return f'<div style="font-size: 14px; font-weight: 700; color: {c["muted"]}; margin: 14px 0 6px">{t}</div>'

    info = (f'<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="{c["muted"]}" stroke-width="2" stroke-linecap="round" '
            f'aria-hidden="true" style="flex: 0 0 auto; margin-top: 1px"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg>')

    def why(t):
        return (f'<div style="display: flex; gap: 6px; margin-top: 8px; font-size: 13px; color: {c["muted"]}; line-height: 1.4">{info}'
                f'<span>{t}</span></div>')

    def phone(inner, title):
        return (f'<div style="flex: 1"><div style="font-size: 13px; font-weight: 700; color: {c["muted"]}; margin-bottom: 8px">{title}</div>'
                f'<div style="border: 1px solid {c["line"]}; border-radius: 18px; background: {c["bg"]}; padding: 4px 20px 16px">{inner}</div></div>')

    counts = ["20", "50", "100", "Custom"]
    choices = ["T / F", "A to C", "A to D", "A to E"]
    after_ad = phone(label("Questions") + pills(counts, "100") + label("Choices") + pills(choices, "A to D", size=15)
                     + f'<div style="margin-top: 10px; font-size: 13px; color: {c["muted"]}">70 of 100 to pass</div>',
                     "After · A to D: 100 can be picked")
    after_ae = phone(label("Questions") + pills(counts, "50", off=("100",))
                     + why("100 won't fit: A to E fits up to 78 on A4. Pick fewer choices or a custom number.")
                     + label("Choices") + pills(choices, "A to E", size=15), "After · A to E: 100 is still off")
    note_after = phone(
        f'<div style="font-size: 14px; font-weight: 700; color: {c["muted"]}; margin: 14px 0 6px">Instructions</div>'
        f'<div style="border: 1.5px solid #B3261E; border-radius: 12px; padding: 12px 14px; font-size: 15px; color: {c["ink"]}; line-height: 1.4">'
        'Choose the best answer. Show your solutions on the back page, and write your section.</div>'
        f'<div style="display: flex; justify-content: space-between; margin-top: 6px; font-size: 12px; color: {c["muted"]}">'
        f'<span>Prints on every sheet</span><span style="font-weight: 700; color: {"#F2B8B5" if dark else "#B3261E"}">85 / 60</span></div>'
        f'<div style="margin-top: 6px; font-size: 13px; font-weight: 700; color: {"#F2B8B5" if dark else "#B3261E"}; line-height: 1.4">'
        'Shorten it to 60 characters to fit 100 questions.</div>',
        "After · a long note on a 100-item sheet")
    perpage_after = phone(
        label("Sheets per A4 page") + pills(["1 full page", "2 cut in half"], "1 full page", off=("2 cut in half",), size=14)
        + f'<div style="margin-top: 6px; font-size: 12px; color: {c["muted"]}; line-height: 1.4">'
        '1 per page fits up to 100, 2 up to 30. This quiz has 100, so 2 per page is off.</div>',
        "After · the per-page line")

    def cap_table(paper):
        th = f'style="text-align: right; padding: 6px 10px; font-weight: 700; color: {c["muted"]}; border-bottom: 1px solid {c["line"]}"'
        rows = []
        for d, cells in CAP[paper].items():
            tds = []
            for i, (b, a) in enumerate(cells):
                shown = min(a, 100)
                hit = b < 100 <= a
                col = c["ok"] if hit else (c["ink"] if a < 100 else c["muted"])
                tds.append(f'<td style="text-align: right; padding: 6px 6px; white-space: nowrap; border-bottom: 1px solid {c["rule"]}; color: {col}; '
                           f'font-weight: {800 if i == 2 else 500}">{b} &rarr; {a}</td>')
            rows.append(f'<tr><td style="padding: 6px 10px; border-bottom: 1px solid {c["rule"]}; font-weight: 700">{d}</td>{"".join(tds)}</tr>')
        return (f'<div style="flex: 1"><div style="font-size: 15px; font-weight: 800; margin: 0 0 6px 10px">{paper} · ID digits down the side</div>'
                f'<table style="width: 100%; border-collapse: collapse; font-size: 14px; font-variant-numeric: tabular-nums">'
                f'<tr><th {th.replace("right", "left")}>ID</</th><th {th}>T/F</th><th {th}>A to C</th><th {th}>A to D</th><th {th}>A to E</th></tr>'
                + "".join(rows) + "</table></div>")

    syn = ""
    if SYN:
        th = f'style="text-align: right; padding: 6px 10px; font-weight: 700; color: {c["muted"]}; border-bottom: 1px solid {c["line"]}"'
        body = "".join(
            f'<tr><td style="padding: 6px 10px; border-bottom: 1px solid {c["rule"]}; font-weight: 700">{k}</td>'
            + "".join(f'<td style="text-align: right; padding: 6px 10px; border-bottom: 1px solid {c["rule"]}">{v}</td>'
                      for v in (m["photos"], m["silent_errors"], f'{m["read_rate"]:.0%}', f'{m["flag_rate"]:.1%}', f'{m["marker_fit_median"]} / {m["marker_fit_max"]}'))
            + "</tr>" for k, m in SYN.items())
        syn = (h("Synthetic read check (engine, hard photos)")
               + f'<div style="padding: 0 28px"><table style="width: 100%; border-collapse: collapse; font-size: 14px; font-variant-numeric: tabular-nums">'
               f'<tr><th {th.replace("right", "left")}>Sheet</th><th {th}>Photos</th><th {th}>Silent errors</th><th {th}>Read</th>'
               f'<th {th}>Flagged</th><th {th}>Marker fit mm (median / max)</th></tr>{body}</table></div>'
               + p("Same fill plans and photo distortions for every sheet (seed 1, 200 dpi, 2000 &times; 1500, <code>--realism hard</code>, "
                   "about 10% faint, double or erased marks). Synthetic only: the paper check is the owner's print-and-scan (spec, (spec, &ldquo;Paper check&rdquo;)ldquo;Print and scan before release(spec, &ldquo;Paper check&rdquo;)rdquo;)."))

    body = "".join([
        f'<div style="padding: 48px 28px 0"><div style="font-size: 13px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: {c["muted"]}">'
        'Full A4 sheet · 100 questions</div><div style="font-size: 26px; font-weight: 800; margin-top: 6px; line-height: 1.25">'
        'Questions also go beside the Student ID, as on the half page</div>'
        f'<div style="font-size: 15px; color: {c["muted"]}; margin-top: 8px; line-height: 1.5">Same 4.5 mm bubbles, same 6.5 &times; 6.0 mm pitch, '
        'same 8 mm column gap. A sheet that fits today is laid out exactly as today. Only a quiz that no longer fits uses the space beside the '
        'ID block: there the teacher&rsquo;s note and MARK legend move up into the half page&rsquo;s band above it.</div></div>',
        h("1 · Before and after (A to D, 6 ID digits)"),
        row(sheet(f"before_a4_88_abcd_6d.png", "<b>Before: 88 at most.</b> Questions start under the ID block (titles y 124). The space right of the ID holds only the note and legend.", "Before: 88 A to D questions, all below the Student ID", True),
            sheet(f"after_a4_100_abcd_6d.png", "<b>After: 100.</b> Columns that clear the ID block start at the top (titles y 55, first row y 67). Note: 2 lines at most; legend without the words.", "After: 100 A to D questions, two columns beside the Student ID")),
        h("2 · More cases, as laid out"),
        row(sheet("after_a4_100_abcd_12d.png", "<b>100 A to D, 12 ID digits.</b> The worst case: only the 4th column clears the ID block. 100 fits exactly.", "100 A to D questions with a 12-digit ID"),
            sheet("after_a4_78_abcde_6d.png", "<b>A to E, 6 digits: 78</b> (was 66). Wider columns: only one clears the ID block. No note.", "78 A to E questions")),
        f'<div style="height: 20px"></div>',
        row(sheet("after_letter_100_abcd_8d.png", "<b>Letter, 100 A to D, 8 digits</b> (Letter was 80). At 10 and 12 digits Letter holds 92.", "Letter: 100 A to D questions"),
            sheet("after_a4_mixed_6d.png", "<b>Mixed:</b> 20 T/F, 60 A to D and two 3-digit numerical answers, 82 items; did not fit before.", "Mixed sections beside the ID")),
        p("Rendered by the engine&rsquo;s own <code>render()</code> from templates laid out by a prototype of the plan&rsquo;s Task 1. The note and legend "
          "are printed by the app, not the engine; here they are drawn at the app&rsquo;s coordinates (<code>panelX</code>, top 37 or 42 mm) so their place shows."),
        h("3 · Capacity (one section, before &rarr; after)"),
        f'<div style="display: flex; gap: 24px; padding: 0 18px">{cap_table("A4")}{cap_table("Letter")}</div>',
        p(f'Green: reaches 100 only with this change. The app caps a quiz at 100 questions, so the form shows min(capacity, 100). '
          'A note never changes capacity: the beside layout always keeps the band above it for the note and legend.'),
        h("4 · New quiz: question options"),
        f'<div style="display: flex; gap: 20px; padding: 0 28px">'
        + phone(f'<img src="before_new_quiz_count{sfx}.png" alt="Before: 100 is greyed, A to D fits up to 88 on A4" style="display: block; width: 100%; height: auto; margin: 10px 0 0">',
                "Before · A to D: 100 is off")
        + after_ad + "</div>",
        f'<div style="height: 20px"></div><div style="display: flex; gap: 20px; padding: 0 28px">{after_ae}{perpage_after}</div>',
        f'<div style="height: 20px"></div><div style="display: flex; gap: 20px; padding: 0 28px">{note_after}<div style="flex: 1"></div></div>',
        p("The form already asks layout what fits, so the 100 pill turns on by itself for A to D (and for A to E on Letter up to 10 digits). "
          "The only new copy is the note limit: a sheet with questions beside the ID has the half page&rsquo;s two-line band, so the note limit "
          "drops from 160 to 60 characters there, and the error says why."),
        syn,
        '<div style="height: 48px"></div>',
    ])
    title = "Sheet 100: questions beside the Student ID" + (" (dark)" if dark else "")
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Atkinson+Hyperlegible+Next:wght@400;500;700;800&amp;display=swap" rel="stylesheet">
<style>
body{{margin:0;background:{c["bg"]}}}
a{{color:inherit;text-decoration:none}}
button{{white-space:nowrap}}
code{{font-size:.92em}}
</style>
</helmet>
<div id="board" style="width: 794px; height: {H}px; box-sizing: border-box; background: {c["bg"]}; color: {c["ink"]}; {F}; position: relative; overflow: hidden">
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":794,"height":{H}}}}}'>
class Component extends DCLogic {{
  renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
"""


(D / "Sheet100.dc.html").write_text(board(LIGHT, False))
(D / "Sheet100Dark.dc.html").write_text(board(DARK, True))
print("ok", H)
