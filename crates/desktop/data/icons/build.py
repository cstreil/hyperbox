#!/usr/bin/env python3
"""Every app icon file, from the brand SVGs in brand/ (drawn by brand/draw.py; the file names stay
those of upstream, so the code that uses them does not change).

- hicolor/scalable/apps/app.hyprpost.Hyprpost.svg and hicolor/<px>x<px>/apps/app.hyprpost.Hyprpost.png:
  the installed app icon, the ink tile with the envelope of four panes.
- hicolor/symbolic/apps/app.hyprpost.Hyprpost[-clear]-symbolic.svg: the one-colour glyph that the
  desktop recolours, for the tray: the panes while mail waits, the outline when the inbox is clear.
- crates/ui/images/hyperbox-icon.png and @2x: the app icon in the app (48 px) and the notification.
- crates/ui/images/hyperbox-empty.png and @2x: the envelope alone, 128 px.
- crates/ui/images/tray/app.hyprpost.Hyprpost-tray-{waits,clear}-<px>.png: the white glyph, for a tray
  that takes pixmaps only (the app makes the black one).
- dev/: the icon of a dev profile (a debug build): the app icon with a "DEV" pill, so the launcher and
  the taskbar tell it from the release app. The app installs it under the profile's app ID
  (dev_launcher.rs). The letters are strokes, so the icon needs no font.
- The macOS icons (the app icon, the DMG's volume icon, the menu bar glyphs) come from macos/build.py,
  on a Mac with Xcode.
The PNGs are rsvg-convert renders.
Run after the brand files change: python3 crates/desktop/data/icons/build.py"""
import pathlib
import shutil
import subprocess

HERE = pathlib.Path(__file__).resolve().parent
BRAND = HERE / 'brand'
IMAGES = HERE.parents[2] / 'ui' / 'images'
APP_ID = 'app.hyprpost.Hyprpost'
HICOLOR = (16, 22, 24, 32, 48, 64, 96, 128, 256, 512)
TRAY = (16, 20, 22, 24, 32, 40, 44, 48, 64)
DEV = (16, 24, 32, 48, 64, 128, 256)
# An amber pill over the lower half of the tile, and D, E and V as dark strokes, 26 px high and 20 px wide.
DEV_PILL = '''<g>
  <rect x="9" y="75" width="110" height="48" rx="14" fill="#ffb020" stroke="#1b1206" stroke-opacity=".35" stroke-width="2"/>
  <path d="M27 86 V112 H35 Q47 112 47 99 Q47 86 35 86 Z M74 86 H54 V112 H74 M54 99 H70 M81 86 L91 112 L101 86"
        fill="none" stroke="#1b1206" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>
 </g>
'''


def copy(svg, out):
    out.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(BRAND / svg, out)


def render(svg, px, out):
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['rsvg-convert', '-w', str(px), '-h', str(px), str(BRAND / svg), '-o', str(out)], check=True)


def main():
    copy('hyperbox.svg', HERE / 'hicolor' / 'scalable' / 'apps' / f'{APP_ID}.svg')
    copy('hyperbox-symbolic.svg', HERE / 'hicolor' / 'symbolic' / 'apps' / f'{APP_ID}-symbolic.svg')
    copy('hyperbox-clear-symbolic.svg', HERE / 'hicolor' / 'symbolic' / 'apps' / f'{APP_ID}-clear-symbolic.svg')
    for px in HICOLOR:
        render('hyperbox.svg', px, HERE / 'hicolor' / f'{px}x{px}' / 'apps' / f'{APP_ID}.png')
    render('hyperbox.svg', 48, IMAGES / 'hyperbox-icon.png')
    render('hyperbox.svg', 96, IMAGES / 'hyperbox-icon@2x.png')
    render('hyperbox-empty.svg', 128, IMAGES / 'hyperbox-empty.png')
    render('hyperbox-empty.svg', 256, IMAGES / 'hyperbox-empty@2x.png')
    for px in TRAY:
        render('mono-hyperbox-depth-white.svg', px, IMAGES / 'tray' / f'{APP_ID}-tray-waits-{px}.png')
        render('mono-hyperbox-depth-clear-white.svg', px, IMAGES / 'tray' / f'{APP_ID}-tray-clear-{px}.png')
    dev = HERE / 'dev' / 'scalable.svg'
    dev.parent.mkdir(parents=True, exist_ok=True)
    dev.write_text((BRAND / 'hyperbox.svg').read_text().replace('</svg>', ' ' + DEV_PILL + '</svg>'))
    for px in DEV:
        subprocess.run(['rsvg-convert', '-w', str(px), '-h', str(px), str(dev), '-o', str(HERE / 'dev' / f'{px}.png')],
                       check=True)
    print('ok')


if __name__ == '__main__':
    main()
