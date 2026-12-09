"""Renders the launcher and iOS icons from mark.svg / mark-small.svg with the Chromium headless shell.
Run from app/: python3 assets/brand/render_icons.py   (needs Pillow only to drop iOS alpha)."""
import glob, os, subprocess, tempfile
from PIL import Image

CHROME = glob.glob(os.path.expanduser('~/.cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell'))[0]
HERE = os.path.dirname(os.path.abspath(__file__))
RES = 'android/app/src/main/res'
IOS = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'


def body(name):  # the shapes inside the <svg>, without the tile
    s = open(os.path.join(HERE, name)).read()
    return s.split('<rect', 1)[1].split('/>', 1)[1].rsplit('</svg>', 1)[0]


def render(svg, px, out):
    with tempfile.TemporaryDirectory() as d:
        html = os.path.join(d, 'i.html')
        open(html, 'w').write(f'<style>html,body{{margin:0;background:transparent}}svg{{display:block}}</style>{svg}')
        subprocess.run([CHROME, '--no-sandbox', '--hide-scrollbars', '--default-background-color=00000000',
                        f'--window-size={px},{px}', f'--screenshot={out}', 'file://' + html],
                       check=True, capture_output=True)


def tile(px, small):  # rounded tile, for the pre-Android-8 launcher
    return open(os.path.join(HERE, 'mark-small.svg' if small else 'mark.svg')).read().replace('width="44" height="44"', f'width="{px}" height="{px}"', 1)


def square(px, small):  # full-bleed, iOS rounds it itself
    return tile(px, small).replace(' rx="11"', '')


def foreground(px):  # 108 dp canvas, grid about 52 dp wide: inside the 66 dp safe zone
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{px}" height="{px}" viewBox="0 0 108 108">'
            f'<g transform="translate(54 54) scale(2) translate(-22.5 -22.5)">{body("mark-small.svg")}</g></svg>')


# The BETA pill (owner's option B, 2026-12-10), at the lower right; in the foreground it stays inside the 66 dp safe zone.
PILL = ('<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="#FFE14D" stroke="#1B1E21" stroke-width="{sw}"/>'
        '<text x="{tx}" y="{ty}" text-anchor="middle" font-family="Arial,Helvetica,sans-serif" font-weight="900" font-size="{fs}" fill="#1B1E21">BETA</text>')


def beta_tile(px):  # 44-unit tile
    pill = PILL.format(x=19, y=29, w=23, h=12, r=6, sw=1.6, tx=30.5, ty=38.3, fs=8)
    return tile(px, True).replace('</svg>', pill + '</svg>')


def beta_foreground(px):  # 108-unit canvas, safe circle r 33 around 54
    pill = PILL.format(x=46, y=63, w=33, h=15, r=7.5, sw=2, tx=62.5, ty=74.3, fs=11)
    return foreground(px).replace('</svg>', pill + '</svg>')


for dpi, k in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    render(tile(round(48 * k), True), round(48 * k), f'{RES}/mipmap-{dpi}/ic_launcher.png')
    render(foreground(round(108 * k)), round(108 * k), f'{RES}/mipmap-{dpi}/ic_launcher_foreground.png')
    render(beta_tile(round(48 * k)), round(48 * k), f'{RES}/mipmap-{dpi}/ic_launcher_beta.png')
    render(beta_foreground(round(108 * k)), round(108 * k), f'{RES}/mipmap-{dpi}/ic_launcher_beta_foreground.png')

for f in glob.glob(f'{IOS}/*.png'):
    px = Image.open(f).width
    render(square(px, px <= 60), px, f)
    Image.open(f).convert('RGB').save(f)
