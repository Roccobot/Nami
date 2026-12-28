#!/usr/bin/env python3
"""Draw the three icons of the view switcher in the toolbar: justified, waterfall and grid.

Usage: scripts/make-view-icons.py

Each icon is four outlined boxes on a canvas of 18 x 14 points, the size of the SF Symbols next to
them in the toolbar. Justified: two rows of the same height, split at different widths. Waterfall:
two columns of the same width, split at different heights. Grid: four equal boxes. The SVG sources
go to FlowVision/Resources/ViewIcons, and a copy of each to its image set in the asset catalog,
where it is a template image that keeps its vector form.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / 'FlowVision/Resources/ViewIcons'
ASSETS = ROOT / 'FlowVision/Resources/Assets.xcassets'

WIDTH, HEIGHT = 18, 14
STROKE = 1.2   # the weight of a regular SF Symbol at this size
GAP = 2        # between two boxes: whole, so that the edges of the boxes are on whole pixels at 1x too
RADIUS = 1.6


def number(value):
    return f'{value:.2f}'.rstrip('0').rstrip('.')


def rounded(x, y, w, h, r):
    """A rounded rectangle as a closed path, clockwise from the top left."""
    r = max(min(r, w / 2, h / 2), 0)
    n = number
    return (f'M{n(x + r)} {n(y)}H{n(x + w - r)}A{n(r)} {n(r)} 0 0 1 {n(x + w)} {n(y + r)}V{n(y + h - r)}'
            f'A{n(r)} {n(r)} 0 0 1 {n(x + w - r)} {n(y + h)}H{n(x + r)}A{n(r)} {n(r)} 0 0 1 {n(x)} {n(y + h - r)}'
            f'V{n(y + r)}A{n(r)} {n(r)} 0 0 1 {n(x + r)} {n(y)}Z')


def box(x, y, w, h):
    """An outlined box: the outer shape and, with the even-odd rule, the hole inside it."""
    return rounded(x, y, w, h, RADIUS) + rounded(x + STROKE, y + STROKE, w - 2 * STROKE, h - 2 * STROKE, RADIUS - STROKE * 0.75)


def split(total, first):
    """Two lengths that fill `total` with a gap between them: the first, and the start and length of the second."""
    return first, first + GAP, total - first - GAP


def justified():
    row = (HEIGHT - GAP) / 2
    boxes = []
    for y, first in ((0, 6), (row + GAP, 10)):
        a, start, b = split(WIDTH, first)
        boxes += [box(0, y, a, row), box(start, y, b, row)]
    return boxes


def waterfall():
    column = (WIDTH - GAP) / 2
    boxes = []
    for x, first in ((0, 8), (column + GAP, 4)):
        a, start, b = split(HEIGHT, first)
        boxes += [box(x, 0, column, a), box(x, start, column, b)]
    return boxes


def grid():
    column, row = (WIDTH - GAP) / 2, (HEIGHT - GAP) / 2
    return [box(x, y, column, row) for y in (0, row + GAP) for x in (0, column + GAP)]


ICONS = {'ViewJustified': justified, 'ViewWaterfall': waterfall, 'ViewGrid': grid}


def main():
    SOURCES.mkdir(parents=True, exist_ok=True)
    for name, draw in ICONS.items():
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{HEIGHT}" viewBox="0 0 {WIDTH} {HEIGHT}">\n'
               f'  <path fill="#000" fill-rule="evenodd" d="{"".join(draw())}"/>\n</svg>\n')
        (SOURCES / f'{name}.svg').write_text(svg)
        image_set = ASSETS / f'{name}.imageset'
        image_set.mkdir(exist_ok=True)
        (image_set / f'{name}.svg').write_text(svg)
        contents = {
            'images': [{'filename': f'{name}.svg', 'idiom': 'universal'}],
            'info': {'author': 'xcode', 'version': 1},
            'properties': {'preserves-vector-representation': True, 'template-rendering-intent': 'template'},
        }
        (image_set / 'Contents.json').write_text(json.dumps(contents, indent=2, separators=(',', ' : ')) + '\n')
        print(f'{name}: {SOURCES / (name + ".svg")}')


if __name__ == '__main__':
    main()
