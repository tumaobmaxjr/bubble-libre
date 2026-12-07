"""Writes the camera-live boards (../*.dc.html). Run: python3 gen_boards.py

The camera is dark in both themes, so each board has no dark twin (as ScanHint.dc.html). Phones are 366 x 640:
the camera picture is 0..520, the bar 520..640, the guide box 16..350 x 72..456 (_CameraLayout's 16 / 72 / 64).
Marker squares are placed from the template's own geometry (8 mm margin, 12 mm square), as the app would map them.
"""

from __future__ import annotations

import math
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent
W, CAM, BAR = 366, 520, 120
GREEN, GREEN_LINE = "#178F55", "#5EE39A"  # found fill (white tick 4.6:1) and the sheet outline
MARGIN, SIZE = 8.0, 12.0  # mm, layout.py MARKER_MARGIN / MARKER_SIZE

ICON = {
    "x": '<path d="M6 6l12 12M18 6L6 18"/>',
    "torch": '<path d="M8 3h8l-1 6h-6L8 3z"/><path d="M9 9v11h6V9"/>',
    "down": '<path d="M12 4v14"/><path d="M6.5 12.5L12 18l5.5-5.5"/>',
    "flag": '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
}


def svg_icon(name: str, size=22, stroke="#fff", width=2.0) -> str:
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{stroke}" stroke-width="{width}" '
            f'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" style="flex: 0 0 auto">{ICON[name]}</svg>')


def guide_rect(aspect: float | None) -> tuple[float, float, float, float]:
    bx, by, bw, bh = 16.0, 72.0, 334.0, 384.0
    if aspect is None:
        return bx, by, bw, bh
    w, h = (bw, bw / aspect) if bw / aspect <= bh else (bh * aspect, bh)
    return bx + (bw - w) / 2, by + (bh - h) / 2, w, h


class Sheet:
    """A paper sheet of w x h mm on the camera: centre (cx, cy) px, s px/mm, turned by deg."""

    def __init__(self, w_mm, h_mm, cx, cy, s, deg):
        self.w, self.h, self.cx, self.cy, self.s, self.t = w_mm, h_mm, cx, cy, s, math.radians(deg)

    def at(self, x, y):
        dx, dy = (x - self.w / 2) * self.s, (y - self.h / 2) * self.s
        c, n = math.cos(self.t), math.sin(self.t)
        return self.cx + dx * c - dy * n, self.cy + dx * n + dy * c

    def marker(self, corner):  # TL, TR, BR, BL (ArUco order), as Template.markerSquaresMm
        ox = MARGIN if corner in (0, 3) else self.w - MARGIN - SIZE
        oy = MARGIN if corner in (0, 1) else self.h - MARGIN - SIZE
        return [self.at(ox, oy), self.at(ox + SIZE, oy), self.at(ox + SIZE, oy + SIZE), self.at(ox, oy + SIZE)]


def pts(quad) -> str:
    return " ".join(f"{x:.1f},{y:.1f}" for x, y in quad)


def grow(quad, by):
    cx, cy = sum(p[0] for p in quad) / 4, sum(p[1] for p in quad) / 4
    out = []
    for x, y in quad:
        d = math.hypot(x - cx, y - cy)
        out.append((x + (x - cx) / d * by, y + (y - cy) / d * by))
    return out


def paper(sh: Sheet, blur=False) -> str:
    """The sheet as the camera shows it: paper, four black markers, a name line and rows of bubbles."""
    s = [f'<polygon points="{pts([sh.at(0, 0), sh.at(sh.w, 0), sh.at(sh.w, sh.h), sh.at(0, sh.h)])}" fill="#E4E2DA"/>']
    for c in range(4):
        s.append(f'<polygon points="{pts(sh.marker(c))}" fill="#15171A"/>')
    (x1, y1), (x2, y2) = sh.at(28, 14), sh.at(sh.w - 28, 14)
    s.append(f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="#8A8A85" stroke-width="1"/>')
    rows = int((sh.h - 56) / 9)
    cols = 2 if sh.w > sh.h else 1
    for col in range(cols):
        for r in range(rows):
            for k in range(4):
                x, y = sh.at(30 + col * 95 + k * 9, 30 + r * 9)
                filled = (r * 3 + col) % 4 == k
                s.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{2.6 * sh.s:.1f}" fill="{"#2A2C2F" if filled else "none"}" '
                         f'stroke="#77776F" stroke-width="0.8"/>')
    flt = ' filter="url(#blur)"' if blur else ""
    return f'<g{flt}>{"".join(s)}</g>'


def found_square(quad) -> str:
    """A marker the camera read: a filled square snapped to it, white edge, white tick. Shape + fill, not colour alone."""
    q = grow(quad, 4)
    cx, cy = sum(p[0] for p in q) / 4, sum(p[1] for p in q) / 4
    k = max(4.0, math.dist(q[0], q[1]) * 0.24)
    tick = f"M{cx - k:.1f},{cy + 0.1 * k:.1f} L{cx - 0.3 * k:.1f},{cy + 0.75 * k:.1f} L{cx + k:.1f},{cy - 0.7 * k:.1f}"
    return (f'<polygon points="{pts(q)}" fill="{GREEN}" stroke="#fff" stroke-width="2" stroke-linejoin="round"/>'
            f'<path d="{tick}" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>')


def target_square(x, y, side) -> str:
    """A corner square not read yet: hollow white, where the sheet's marker should sit inside the guide."""
    return (f'<rect x="{x:.1f}" y="{y:.1f}" width="{side:.1f}" height="{side:.1f}" rx="2" fill="none" '
            f'stroke="rgba(255,255,255,.9)" stroke-width="2.5"/>')


def guide(aspect, found: set[int], before: bool) -> str:
    gx, gy, gw, gh = guide_rect(aspect)
    if aspect is None:  # scan anywhere: four brackets that promise no shape (as today)
        arm = 'fill="none" stroke="rgba(255,255,255,.85)" stroke-width="3" stroke-linecap="round"'
        a = 36
        return "".join([
            f'<path d="M{gx},{gy + a} V{gy + 10} Q{gx},{gy} {gx + 10},{gy} H{gx + a}" {arm}/>',
            f'<path d="M{gx + gw - a},{gy} H{gx + gw - 10} Q{gx + gw},{gy} {gx + gw},{gy + 10} V{gy + a}" {arm}/>',
            f'<path d="M{gx},{gy + gh - a} V{gy + gh - 10} Q{gx},{gy + gh} {gx + 10},{gy + gh} H{gx + a}" {arm}/>',
            f'<path d="M{gx + gw - a},{gy + gh} H{gx + gw - 10} Q{gx + gw},{gy + gh} {gx + gw},{gy + gh - 10} V{gy + gh - a}" {arm}/>',
        ])
    out = [
        # dim outside the sheet by 28%, as _DimOutside
        f'<path d="M0,0 H{W} V{CAM} H0 Z M{gx + 8},{gy} H{gx + gw - 8} Q{gx + gw},{gy} {gx + gw},{gy + 8} V{gy + gh - 8} '
        f'Q{gx + gw},{gy + gh} {gx + gw - 8},{gy + gh} H{gx + 8} Q{gx},{gy + gh} {gx},{gy + gh - 8} V{gy + 8} Q{gx},{gy} {gx + 8},{gy} Z" '
        f'fill="rgba(0,0,0,.28)" fill-rule="evenodd"/>',
        f'<rect x="{gx:.1f}" y="{gy:.1f}" width="{gw:.1f}" height="{gh:.1f}" rx="8" fill="none" stroke="rgba(255,255,255,.75)" stroke-width="2"/>',
    ]
    if before:  # today: 16 px filled squares, 8 px in from the 2 px border, whatever the sheet's size
        for x, y in [(gx + 10, gy + 10), (gx + gw - 26, gy + 10), (gx + gw - 26, gy + gh - 26), (gx + 10, gy + gh - 26)]:
            out.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="16" height="16" rx="2" fill="rgba(255,255,255,.85)"/>')
        return "".join(out)
    mm = gw / 210.0  # the boards show A4 and the half sheet, both 210 mm wide; the app uses the template's width
    side, m = SIZE * mm, MARGIN * mm
    spots = [(gx + m, gy + m), (gx + gw - m - side, gy + m), (gx + gw - m - side, gy + gh - m - side), (gx + m, gy + gh - m - side)]
    for c, (x, y) in enumerate(spots):
        if c not in found:
            out.append(target_square(x, y, side))
    return "".join(out)


def pill(text: str, glyph: str | None = None) -> str:
    g = svg_icon(glyph, 18, "#fff", 2.2) if glyph else ""
    return (f'<div style="position: absolute; left: 16px; right: 16px; bottom: {BAR + 24}px; display: flex; justify-content: center; z-index: 3">'
            f'<span style="display: inline-flex; gap: 8px; align-items: center; padding: 8px 14px; border-radius: 20px; background: rgba(0,0,0,.54); '
            f'color: #fff; font-size: 15px; font-weight: 700; max-width: 320px; line-height: 1.35; box-sizing: border-box">{g}<span>{text}</span></span></div>')


def chrome(title="Grade 8 Rizal", count="12 / 20") -> str:
    top = (f'<div style="position: absolute; top: 12px; left: 12px; right: 12px; display: flex; gap: 8px; align-items: flex-start; z-index: 3">'
           f'<span style="width: 48px; height: 48px; border-radius: 50%; background: rgba(13,15,16,.72); display: flex; align-items: center; justify-content: center">{svg_icon("x", 22, "#fff", 2.4)}</span>'
           f'<span style="flex: 1; border-radius: 14px; background: rgba(13,15,16,.72); padding: 8px 14px; box-sizing: border-box"><span style="display: flex; align-items: center; gap: 8px; font-size: 13px; font-weight: 700">'
           f'<span style="width: 10px; height: 10px; border-radius: 50%; background: #3B82C4"></span><span style="flex: 1">{title}</span><span>{count}</span></span>'
           f'<span style="display: block; margin-top: 6px; height: 6px; border-radius: 3px; background: rgba(255,255,255,.28)"><span style="display: block; width: 60%; height: 6px; border-radius: 3px; background: #FBFBF8"></span></span></span></div>')
    bar = (f'<div style="position: absolute; left: 0; right: 0; bottom: 0; height: {BAR}px; background: #0E1012; display: flex; align-items: center; justify-content: space-between; padding: 0 24px; box-sizing: border-box; z-index: 3">'
           f'<span style="width: 52px; height: 52px; border-radius: 50%; background: #23262A; display: flex; align-items: center; justify-content: center">{svg_icon("torch")}</span>'
           f'<span style="width: 84px; height: 84px; border-radius: 50%; border: 4px solid #fff; box-sizing: border-box; display: flex; align-items: center; justify-content: center"><span style="width: 66px; height: 66px; border-radius: 50%; background: #fff"></span></span>'
           f'<span style="width: 52px"></span></div>')
    return top + bar


def phone(sheet: Sheet | None, aspect, found: set[int], hint: str, *, glyph=None, before=False, stretch=1.0, blur=False,
          title="Grade 8 Rizal", count="12 / 20") -> str:
    found_svg, outline = "", ""
    if sheet and not before:
        found_svg = "".join(found_square(sheet.marker(c)) for c in sorted(found))
        if found == {0, 1, 2, 3}:  # all four: the sheet's outline joins their outer corners
            outer = [sheet.marker(0)[0], sheet.marker(1)[1], sheet.marker(2)[2], sheet.marker(3)[3]]
            outline = f'<polygon points="{pts(outer)}" fill="none" stroke="{GREEN_LINE}" stroke-width="3" stroke-linejoin="round"/>'
    # before: the preview is pulled to the box's shape (AspectRatio under tight constraints), so the paper is stretched
    pic = paper(sheet, blur) if sheet else ""
    if stretch != 1.0:
        pic = f'<g transform="translate({W / 2},0) scale({stretch},1) translate({-W / 2},0)">{pic}</g>'
    svg = (f'<svg width="{W}" height="{CAM}" viewBox="0 0 {W} {CAM}" style="position: absolute; left: 0; top: 0" aria-hidden="true">'
           f'<defs><filter id="blur"><feGaussianBlur stdDeviation="1.4"/></filter>'
           f'<radialGradient id="desk" cx="50%" cy="45%" r="75%"><stop offset="0" stop-color="#5B5650"/><stop offset="1" stop-color="#2E2B28"/></radialGradient></defs>'
           f'<rect width="{W}" height="{CAM}" fill="url(#desk)"/>{pic}{guide(aspect, found, before)}{outline}{found_svg}</svg>')
    return (f'<div style="margin: 0 12px; width: {W}px; height: 640px; border-radius: 18px; overflow: hidden; background: #0E1012; position: relative; color: #fff">'
            f'{svg}{chrome(title, count)}{pill(hint, glyph)}</div>')


def head(n: str, title: str) -> str:
    return (f'<div style="padding: 26px 20px 10px; font-size: 13px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: #A3A7AB">{n} · {title}</div>')


def note(text: str) -> str:
    return f'<div style="padding: 10px 20px 0; font-size: 13px; color: #A3A7AB; line-height: 1.45">{text}</div>'


# measured: the lowest painted pixel + 48 in a headless render; recompute if the content changes
HEIGHTS = {"CameraLive": 3766, "CameraLiveHalf": 2390, "CameraLiveStuck": 1237}


def board(name: str, title: str, lede: str, body: str) -> None:
    height = HEIGHTS.get(name) or 120 + body.count("height: 640px") * 800 + body.count("<!--extra-->") * 360 + body.count("padding: 10px 20px 0") * 10
    html = f"""<!doctype html>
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
body{{margin:0;background:#0E1012}}
code{{font-size:12px}}
</style>
</helmet>
<div style="width: 390px; height: {height}px; box-sizing: border-box; background: #0E1012; color: #FBFBF8; font-family: 'Atkinson Hyperlegible Next', system-ui, sans-serif; position: relative; overflow: hidden">
  <div style="padding: 52px 20px 0">
    <div style="font-size: 13px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: #A3A7AB">{title}</div>
    <div style="font-size: 15px; color: #A3A7AB; margin-top: 6px; line-height: 1.4">{lede}</div>
  </div>
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":{height}}}}}'>
class Component extends DCLogic {{
  renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
"""
    (OUT / f"{name}.dc.html").write_text(html)


A4 = 210 / 297
HALF = 210 / 148.5


def why_box() -> str:
    """Item 3: the preview's 9:16 picture pulled to the box's shape, with the numbers."""
    return ("<!--extra-->" + head("Why", "the squares miss the camera today") +
            '<div style="margin: 0 20px; display: flex; gap: 14px; align-items: flex-end">'
            '<div style="text-align: center; font-size: 12px; color: #A3A7AB"><div style="width: 81px; height: 144px; border: 2px solid #5EE39A; box-sizing: border-box; margin: 0 auto 6px"></div>camera picture<br>9 : 16 (0.5625)</div>'
            '<div style="font-size: 22px; color: #A3A7AB; padding-bottom: 60px">→</div>'
            '<div style="text-align: center; font-size: 12px; color: #A3A7AB"><div style="width: 90px; height: 144px; border: 2px dashed #FFB4A2; box-sizing: border-box; margin: 0 auto 6px"></div>box it is forced into<br>360 × 576 dp (0.625)</div>'
            '<div style="text-align: center; font-size: 12px; color: #A3A7AB"><div style="width: 90px; height: 144px; border: 2px solid #5EE39A; box-sizing: border-box; margin: 0 auto 6px; position: relative; overflow: hidden"><div style="position: absolute; left: -2px; right: -2px; top: 0; bottom: 0; border-left: 2px dotted #A3A7AB; border-right: 2px dotted #A3A7AB"></div></div>after: cover<br>fills, crops the sides</div></div>' +
            note("<code>CameraPreview</code> is an <code>AspectRatio</code>; in the pane's <code>Stack(fit: expand)</code> it gets tight constraints, "
                 "so the picture is pulled to the box: 11% wider than real on a 360 × 800 dp phone with 3-button navigation, about 1 to 4% with "
                 "gesture navigation. The guide is laid out on its own and its squares are 16 px whatever the sheet's size, while a real marker "
                 "is 12 mm, 8 mm in: on an A4 guide 272 px wide that is 15.5 px at 10.4 px in, on a half sheet 334 px wide 19 px at 12.7 px in. "
                 "Nothing links what the camera sees to what is drawn."))


def main() -> None:
    a4 = guide_rect(A4)
    gcx, gcy = a4[0] + a4[2] / 2, a4[1] + a4[3] / 2
    s = a4[2] / 210 * 0.95
    centred = Sheet(210, 297, gcx + 6, gcy + 4, s, -4)
    low = Sheet(210, 297, gcx + 14, gcy + 150, s, -4)  # bottom corners under the bar: 2 found
    body = (
        head("Before", "today, sheet in the guide") +
        phone(centred, A4, set(), "Hold still", before=True, stretch=1.11) +
        note("Today's white squares are fixed: they do not move when the camera reads a corner, so nothing says it worked. The picture is stretched (here 11%), so the paper never sits on the outline.") +
        why_box() +
        head("After 1", "no corner read") +
        phone(None, A4, set(), "Show all four corner squares") +
        note("The guide as today, with its four corner squares hollow: where the sheet's black squares go. Each is now placed and sized from the sheet's own corner squares (12 mm, 8 mm in), so a sheet that fills the guide lands on them.") +
        head("After 2", "two corners read") +
        phone(low, A4, {0, 1}, "Show all four corner squares") +
        note("Each corner the camera reads gets a filled square snapped onto it, with a tick. Its hollow target goes. Filled + tick is the sign, the green only adds to it. The square sits on the real marker, wherever the sheet is, mapped from the frame to the screen.") +
        head("After 4", "all four read") +
        phone(centred, A4, {0, 1, 2, 3}, "Hold still") +
        note("All four read: the sheet's outline is drawn through their outer corners. The hint keeps today's words (Hold still, then the photo is taken and the Saved animation flies from the guide as today).")
    )
    board("CameraLive", "Scan · the camera reads the corners",
          "The squares follow the sheet's corner squares as the camera reads them. One sheet per page here (A4); a quarter sheet is the same shape. Camera colours, the same in both themes.",
          body)

    half = guide_rect(HALF)
    hcx, hcy = half[0] + half[2] / 2, half[1] + half[3] / 2
    hs = half[2] / 210 * 0.95
    hcentred = Sheet(210, 148.5, hcx - 4, hcy + 3, hs, 3)
    hright = Sheet(210, 148.5, hcx + 150, hcy + 10, hs, 3)  # left half in view: 2 found
    any_sheet = Sheet(210, 297, 183 + 30, 264 + 80, s * 0.95, 6)  # bottom right under the bar
    body = (
        head("Half 2", "half sheet, two corners read") +
        phone(hright, HALF, {0, 3}, "Show all four corner squares", title="Grade 7 Mabini", count="4 / 38") +
        note("The guide is the cut half sheet, wide. The two read corners are the left ones; the right targets stay hollow.") +
        head("Half 4", "half sheet, all four read") +
        phone(hcentred, HALF, {0, 1, 2, 3}, "Hold still", title="Grade 7 Mabini", count="4 / 38") +
        head("Anywhere", "scan anywhere, three corners read") +
        phone(any_sheet, None, {0, 1, 3}, "Show all four corner squares", title="Scan anywhere", count="3 saved") +
        note("Scan anywhere does not know the sheet's shape yet: the four brackets stay as today, with no targets. Read corners still get their filled squares, so the teacher sees which one is missing (here the bottom right, under the hand or out of view).")
    )
    board("CameraLiveHalf", "Scan · half sheet and scan anywhere",
          "The same squares on the other guides. Camera colours, the same in both themes.", body)

    body = (
        head("Stuck", "all four read, too dark or blurry") +
        phone(Sheet(210, 297, gcx + 4, gcy - 20, s * 0.85, -4), A4, {0, 1, 2, 3}, "Too dark or blurry. Tap the button to take it.", glyph="down", blur=True) +
        note("All four are read, so all four squares are filled and the outline is drawn: the teacher sees the sheet is found and the problem is the picture. The stuck words and the arrow to the shutter are today's.") +
        head("Motion", "how the squares move") +
        note("A read square moves to the next reading in 0.4 s (the camera is read twice a second), so it glides instead of jumping. With Remove animations on (reduced motion) it jumps. A square not read again within 1 s goes back to its hollow target. The colours never flash.") +
        "<!--extra-->" +
        head("Screen reader", "no new words") +
        note("The squares are a picture only (as the guide is today). The hint pill says the same thing in words, and stays the only thing read out.")
    )
    board("CameraLiveStuck", "Scan · stuck, motion and screen reader",
          "The stuck state with live squares, and how the squares move. Camera colours, the same in both themes.", body)


if __name__ == "__main__":
    main()
