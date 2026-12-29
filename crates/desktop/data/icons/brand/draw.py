#!/usr/bin/env python3
"""Draws the Hyprpost brand files in this folder (docs/adr/fork-0004): an envelope of four tiled
windows. The file names stay those of upstream, so the code that uses them does not change.

    python3 crates/desktop/data/icons/brand/draw.py

Then run ../build.py (rsvg-convert) and, on a Mac with Xcode, ../macos/build.py."""
import math
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
FLAP, LEFT, RIGHT, FRONT = '#ffb35c', '#ff7a59', '#f2557a', '#ff9a62'
INK = ('#2a3042', '#12151f')


def inset(points, d):
    """The convex polygon with each edge moved `d` inwards."""
    n = len(points)
    area = sum(points[i][0] * points[(i + 1) % n][1] - points[(i + 1) % n][0] * points[i][1] for i in range(n))
    side = 1 if area > 0 else -1
    lines = []
    for i in range(n):
        (x1, y1), (x2, y2) = points[i], points[(i + 1) % n]
        dx, dy = x2 - x1, y2 - y1
        length = math.hypot(dx, dy)
        lines.append((x1 - dy / length * side * d, y1 + dx / length * side * d, dx, dy))
    out = []
    for i in range(n):
        x1, y1, a, b = lines[i - 1]
        x2, y2, c, e = lines[i]
        t = ((x2 - x1) * e - (y2 - y1) * c) / (a * e - b * c)
        out.append((x1 + a * t, y1 + b * t))
    return out


def pane(points, gap, radius):
    """The path of one pane: half the gap away from its neighbours, with round corners."""
    p = inset(points, gap / 2)
    n = len(p)
    d = []
    for i in range(n):
        (px, py), (x, y), (nx, ny) = p[i - 1], p[i], p[(i + 1) % n]
        a, b = math.hypot(px - x, py - y), math.hypot(nx - x, ny - y)
        half = math.acos(((px - x) * (nx - x) + (py - y) * (ny - y)) / (a * b)) / 2
        cut = min(radius / math.tan(half), 0.45 * a, 0.45 * b)
        r = cut * math.tan(half)
        sweep = 1 if (x - px) * (ny - y) - (y - py) * (nx - x) > 0 else 0
        x1, y1 = x + (px - x) * cut / a, y + (py - y) * cut / a
        x2, y2 = x + (nx - x) * cut / b, y + (ny - y) * cut / b
        d.append(f"{'L' if d else 'M'}{x1:.2f} {y1:.2f} A{r:.2f} {r:.2f} 0 0 {sweep} {x2:.2f} {y2:.2f}")
    return ' '.join(d) + ' Z'


def envelope(x0, y0, x1, y1, gap, radius):
    """The four panes in the box x0..x1, y0..y1: flap, left, right, front."""
    c = ((x0 + x1) / 2, y0 + (y1 - y0) * 0.575)
    a, b, e, f = (x0, y0), (x1, y0), (x1, y1), (x0, y1)
    return [pane(q, gap, radius) for q in ([a, b, c], [a, c, f], [b, e, c], [c, e, f])]


def svg(size, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}" width="{size}" height="{size}">\n'
            f'{body}\n</svg>\n')


def paths(shapes, fills):
    return '\n'.join(f' <path d="{d}" fill="{f}"/>' for d, f in zip(shapes, fills))


COLORS = (FLAP, LEFT, RIGHT, FRONT)
# The app icon on a 128 grid: the ink tile with the envelope.
MARK = envelope(25, 37.5, 103, 90.5, 4, 2.6)
TILE = (f' <defs><linearGradient id="ink" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{INK[0]}"/>'
        f'<stop offset="1" stop-color="{INK[1]}"/></linearGradient></defs>\n'
        ' <rect x="8" y="8" width="112" height="112" rx="26" fill="url(#ink)"/>\n'
        ' <rect x="8.4" y="8.4" width="111.2" height="111.2" rx="25.6" fill="none" stroke="#fff" stroke-opacity=".12" stroke-width=".8"/>\n')
# The glyph on a 16 grid: the four panes while mail waits, the outline of an envelope when the inbox is clear.
GLYPH = envelope(0.8, 2.6, 15.2, 13.4, 1.15, 0.5)
OUTLINE = 'M2.9 3.35 H13.1 A1.35 1.35 0 0 1 14.45 4.7 V11.3 A1.35 1.35 0 0 1 13.1 12.65 H2.9 A1.35 1.35 0 0 1 1.55 11.3 V4.7 A1.35 1.35 0 0 1 2.9 3.35 Z M2.1 4 L8 8.7 L13.9 4'
SCHEME = ' <style id="current-color-scheme" type="text/css">.ColorScheme-Text { color: #fcfcfc; }</style>\n'
DEPTH = (1, 0.8, 0.8, 0.6)


def glyph(waits, fill, extra='', depth=True):
    if not waits:
        return (f' <path {extra}d="{OUTLINE}" fill="none" stroke="{fill}" stroke-width="1.3" stroke-linejoin="round" '
                'stroke-linecap="round"/>')
    return '\n'.join(f' <path {extra}d="{d}" fill="{fill}"' + (f' fill-opacity="{o}"' if depth and o < 1 else '') + '/>'
                     for d, o in zip(GLYPH, DEPTH))


def main():
    mark = paths(MARK, COLORS)
    out = {
        'hyperbox.svg': svg(128, TILE + mark),
        'hyperbox-tile.svg': svg(128, TILE.replace('x="8" y="8" width="112" height="112" rx="26"', 'width="128" height="128"') + mark),
        # The mark alone, larger, for a page of the app.
        'hyperbox-empty.svg': svg(128, paths(envelope(8, 27, 120, 103, 5, 3.4), COLORS)),
        'hyperbox-symbolic.svg': svg(16, SCHEME + glyph(True, 'currentColor', 'class="ColorScheme-Text" ')),
        'hyperbox-clear-symbolic.svg': svg(16, SCHEME + glyph(False, 'currentColor', 'class="ColorScheme-Text" ')),
        'mono-hyperbox-white.svg': svg(16, glyph(True, '#fff', depth=False)),
        'mono-hyperbox-clear-white.svg': svg(16, glyph(False, '#fff')),
        'mono-hyperbox-depth-white.svg': svg(16, glyph(True, '#fff')),
        'mono-hyperbox-depth-clear-white.svg': svg(16, glyph(False, '#fff')),
    }
    for name, text in out.items():
        (HERE / name).write_text(text)
    print('ok')


if __name__ == '__main__':
    main()
