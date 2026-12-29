#!/usr/bin/env python3
"""Every macOS icon file, from the Hyprpost brand (../brand/draw.py). Run on a Mac with Xcode 26 or
later (Icon Composer's `actool`), rsvg-convert, numpy and Pillow, after a brand change:

    python3 crates/desktop/data/icons/macos/build.py

It writes, next to itself:
- Hyprpost.icon/ and Hyprpost-dev.icon/: the app icon as Icon Composer documents (macOS 26 and later
  draw them with Liquid Glass and make the dark, clear and tinted looks). Two layers: the envelope of
  four panes over the ink ground. The dev icon adds the DEV pill.
- Assets.car, Assets-dev.car (the icon for macOS 26 and later, CFBundleIconName "Hyprpost") and
  hyprpost.icns, hyprpost-dev.icns (the same icon for older macOS and for vpk), compiled by actool.
- hyprpost-volume.icns: the mounted DMG on the desktop: a 3D drive in Apple's drive form
  (volume/drive.png, rendered by volume/render.py in Blender), with the app icon on it.
- menubar-{waits,clear}.png and @2x: the menu bar item's template images: the four panes while mail
  waits, the outline of an envelope when the inbox is clear."""
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageChops, ImageCms, ImageFilter

HERE = pathlib.Path(__file__).resolve().parent
BRAND = HERE.parent / 'brand'
sys.path.insert(0, str(BRAND))
import draw  # noqa: E402

# The PNG layers say they are sRGB, so actool does not have to guess.
SRGB = ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()


# Colour: the brand authors every colour in OKLCH.
def to_srgb(L, C, h):
    """OKLCH arrays to 8-bit sRGB values (floats, 0..255)."""
    a, b = C * np.cos(np.radians(h)), C * np.sin(np.radians(h))
    l_ = L + 0.3963377774 * a + 0.2158037573 * b
    m_ = L - 0.1055613458 * a - 0.0638541728 * b
    s_ = L - 0.0894841775 * a - 1.2914855480 * b
    l, m, s = l_ ** 3, m_ ** 3, s_ ** 3
    rgb = np.stack([4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s], -1).clip(0, 1)
    return np.where(rgb <= 0.0031308, 12.92 * rgb, 1.055 * rgb ** (1 / 2.4) - 0.055) * 255


def oklch(L, C, h):
    return tuple(int(round(v)) for v in to_srgb(np.array(L), np.array(C), np.array(h)))


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


# The lilac light (owner, 2026-12-05: the Mac icon's ground is light brand colour, not ink): a mesh
# of soft spots in OKLCH, (x, y, radius) in units of the shorter side, light enough that the indigo
# box keeps its contrast.
LILAC_BASE = (0.86, 0.07, 285)
LILAC_SPOTS = (
    (0.05, 0.00, 0.35, (0.95, 0.035, 290), 0.95),  # light from the top left
    (1.00, 0.10, 0.32, (0.80, 0.100, 275), 0.80),
    (0.00, 1.00, 0.40, (0.74, 0.120, 285), 0.85),
    (1.00, 1.00, 0.38, (0.78, 0.100, 255), 0.80),  # a cool corner
)


def lilac_rgb(w, h, spots=LILAC_SPOTS, base=LILAC_BASE):
    """The lilac ground at w x h as sRGB floats (0..255), not dithered."""
    y, x = np.mgrid[0:h, 0:w].astype(float)
    unit = min(w, h)
    L, C, H = (np.full((h, w), v) for v in base)
    for cx, cy, r, (l, c, hue), a in spots:
        wgt = a * np.exp(-((x - cx * w) ** 2 + (y - cy * h) ** 2) / (2 * (r * unit) ** 2))
        L, C, H = L * (1 - wgt) + l * wgt, C * (1 - wgt) + c * wgt, H * (1 - wgt) + hue * wgt
    return to_srgb(L, C, H)


def lilac(w, h, spots=LILAC_SPOTS, seed=5, base=LILAC_BASE):
    """The lilac ground at w x h, dithered (no banding)."""
    rgb = lilac_rgb(w, h, spots, base)
    rgb = rgb + np.random.default_rng(seed).uniform(-0.8, 0.8, (h, w, 3))
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


def volume_albedo(w, h, bay):
    """The drive's colours (sRGB, 0..1) over the silhouette's box at w x h, as two layers that
    volume/render.py bakes into the model: the face (the lilac over the face above row `bay`, its last
    row held below it, where the face shows beside the bay's ends) and the bay (neutral aluminium, light
    at its top, from row `bay` down)."""
    face = lilac_rgb(w, bay)
    face = np.repeat(face @ np.array([[0.299], [0.587], [0.114]]), 3, 1 if face.ndim == 2 else 2)
    face = np.concatenate([face, np.repeat(face[-1:], h - bay, 0)])
    t = np.linspace(0, 1, h - bay)[:, None]
    shade = to_srgb(0.93 - 0.13 * t, 0.004 + 0.002 * t, np.full_like(t, 285.0))
    shade = np.repeat(np.concatenate([np.repeat(shade[:1], bay, 0), shade]), w, 1)
    return np.stack([face, shade]) / 255


# The tile of the 128 grid (8..120) fills the 1024 px canvas: macOS cuts the corners itself.
TILE_SCALE = 1024 / 112


def on_tile(body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            f'<g transform="scale({TILE_SCALE:.4f}) translate(-8 -8)">{body}</g></svg>')


def ink(size, seed=5):
    """The ink ground, from the brand's two ends, dithered (no banding)."""
    top, end = (np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], float) for c in draw.INK)
    t = np.linspace(0, 1, size)[:, None, None]
    rgb = np.broadcast_to(top * (1 - t) + end * t, (size, size, 3))
    rgb = rgb + np.random.default_rng(seed).uniform(-0.8, 0.8, rgb.shape)
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


# The dev profile's pill (as ../build.py draws it on the Linux dev icon): amber, the letters as strokes.
DEV_PILL = '''<g>
  <rect x="9" y="75" width="110" height="48" rx="14" fill="#ffb020" stroke="#1b1206" stroke-opacity=".35" stroke-width="2"/>
  <path d="M27 86 V112 H35 Q47 112 47 99 Q47 86 35 86 Z M74 86 H54 V112 H74 M54 99 H70 M81 86 L91 112 L101 86"
        fill="none" stroke="#1b1206" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>
 </g>'''
# The face's edge: a mid indigo that separates the light face from a dark and from a light desktop.
EDGE = oklch(0.60, 0.10, 282)


def icon_document(out, dev):
    """An Icon Composer document: the envelope over the ink ground; a dev icon adds the pill."""
    if out.exists():
        shutil.rmtree(out)
    assets = out / 'Assets'
    assets.mkdir(parents=True)
    ink(1024).save(assets / 'ground.png', icc_profile=SRGB)
    (assets / 'box.svg').write_text(on_tile(draw.paths(draw.MARK, draw.COLORS)))
    layer = lambda name, ext='svg': {'image-name': f'{name}.{ext}', 'name': name, 'glass': False, 'fill': 'none'}
    groups = [
        {'name': 'box', 'layers': [layer('box')], 'shadow': {'kind': 'neutral', 'opacity': 0.5},
         'translucency': {'enabled': False, 'value': 0}},
        {'name': 'ground', 'layers': [layer('ground', 'png')], 'shadow': {'kind': 'none', 'opacity': 0},
         'translucency': {'enabled': False, 'value': 0}},
    ]
    if dev:
        (assets / 'dev.svg').write_text(
            on_tile(f'<g transform="translate(64 92) scale(.8) translate(-64 -92)">{DEV_PILL}</g>'))
        groups.insert(0, {'name': 'dev', 'layers': [layer('dev')], 'shadow': {'kind': 'neutral', 'opacity': 0.4},
                          'translucency': {'enabled': False, 'value': 0}})
    base = ','.join(f'{int(draw.INK[0][i:i + 2], 16) / 255:.4f}' for i in (1, 3, 5))
    doc = {'groups': groups, 'fill': {'solid': f'srgb:{base},1.0'},
           'supported-platforms': {'squares': ['macOS']}}
    (out / 'icon.json').write_text(json.dumps(doc, indent=2) + '\n')


def compile_icon(document, car, icns):
    """actool: the Assets.car that macOS 26 and later read (CFBundleIconName "Hyprpost") and the .icns
    for older macOS."""
    with tempfile.TemporaryDirectory() as scratch:
        # actool names the icon after the document: both variants compile as "Hyprpost".
        source = pathlib.Path(scratch) / 'src' / 'Hyprpost.icon'
        shutil.copytree(document, source)
        subprocess.run(['xcrun', 'actool', str(source), '--compile', scratch, '--platform', 'macosx',
                        '--minimum-deployment-target', '13.0', '--app-icon', 'Hyprpost',
                        '--output-partial-info-plist', f'{scratch}/partial.plist'],
                       check=True, stdout=subprocess.DEVNULL)
        shutil.copyfile(f'{scratch}/Assets.car', car)
        shutil.copyfile(f'{scratch}/Hyprpost.icns', icns)


def svg_png(svg_text, px):
    with tempfile.TemporaryDirectory() as scratch:
        (pathlib.Path(scratch) / 'in.svg').write_text(svg_text)
        subprocess.run(['rsvg-convert', '-w', str(px), '-h', str(px), f'{scratch}/in.svg', '-o', f'{scratch}/out.png'],
                       check=True)
        return Image.open(f'{scratch}/out.png').convert('RGBA')


# The volume icon: volume/render.py renders the drive in 3D (Blender); here the box goes on its face.
VOLUME_TOP, VOLUME_JOINT = 74, 842  # the drive's top and the top of its bay
# The whole-pixel edge of the small sizes: the face's mid indigo, a neutral grey on the bay.
BAY_EDGE = oklch(0.62, 0.006, 285)


def volume(drive=HERE / 'volume' / 'drive.png', out=HERE):
    """The rendered drive with the app icon 460 px wide on its face, as hyprpost-volume.icns and hyprpost-volume-512.png."""
    image = Image.open(drive).convert('RGBA')
    side = round(460 * image.width / 1024)
    icon = svg_png((BRAND / 'hyperbox.svg').read_text(), side)
    final = image.copy()
    middle = (VOLUME_TOP + VOLUME_JOINT) / 2 * image.height / 1024
    final.alpha_composite(icon, ((image.width - side) // 2, round(middle - side / 2)))
    body = image.getchannel('A').point(lambda v: 255 if v > 200 else 0)  # not the contact shadow

    def at(px):
        """The icon at `px`. Below 256 px the drive's lit edge is thinner than a pixel, so it gets a
        whole-pixel edge (1 px, 2 px at 128) that keeps it sharp on a light and on a dark desktop."""
        icon = final.resize((px, px), Image.BOX)  # a box filter cannot ring: no dark seam row
        if px >= 256:
            return icon
        mask = body.resize((px, px), Image.LANCZOS).point(lambda v: 255 if v >= 128 else 0)
        width = 2 if px >= 128 else 1
        ring = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(2 * width + 1)))
        edge = Image.new('RGBA', (px, px), EDGE + (0,))
        joint = round(VOLUME_JOINT * px / image.height)
        edge.paste(BAY_EDGE + (0,), (0, joint, px, px))
        edge.putalpha(ring)
        return Image.alpha_composite(icon, edge)

    with tempfile.TemporaryDirectory() as scratch:
        iconset = pathlib.Path(scratch) / 'volume.iconset'
        iconset.mkdir()
        for px in (16, 32, 128, 256, 512):
            at(px).save(iconset / f'icon_{px}x{px}.png')
            at(px * 2).save(iconset / f'icon_{px}x{px}@2x.png')
        subprocess.run(['iconutil', '-c', 'icns', str(iconset), '-o', str(out / 'hyprpost-volume.icns')], check=True)
    final.resize((512, 512), Image.BOX).save(out / 'hyprpost-volume-512.png')


# The menu bar glyph, black for a template image: the brand's 16 unit glyph on an 18 pt canvas.
def glyphs():
    for name, waits in (('waits', True), ('clear', False)):
        svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18" width="18" height="18">'
               f'<g transform="translate(1 1)">{draw.glyph(waits, "#000")}</g></svg>')
        svg_png(svg, 36).save(HERE / f'menubar-{name}@2x.png')
        svg_png(svg, 18).save(HERE / f'menubar-{name}.png')


def main():
    for dev, suffix in ((False, ''), (True, '-dev')):
        document = HERE / f'Hyprpost{suffix}.icon'
        icon_document(document, dev)
        compile_icon(document, HERE / f'Assets{suffix}.car', HERE / f'hyprpost{suffix}.icns')
    volume()
    glyphs()
    print('ok')


if __name__ == '__main__':
    main()
