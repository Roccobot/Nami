#!/usr/bin/env python3
"""Move the download page of the hub to a new release.

Usage: scripts/page-release.py <version> <page folder> [--images] [--date YYYY-MM-DD]

Changes the download links, the version and the date in index.html, in both languages. --images
also raises the ?v= of icon.png and preview.jpg, to be used when page-images.py has redrawn them.
It stops, and writes nothing, when the page does not hold one version only.
"""
import argparse
import datetime
import re
import sys
from pathlib import Path

EN = 'January February March April May June July August September October November December'.split()
IT = ('gennaio febbraio marzo aprile maggio giugno luglio agosto settembre ottobre novembre '
      'dicembre').split()


def main():
    args = argparse.ArgumentParser()
    args.add_argument('version')
    args.add_argument('folder', type=Path)
    args.add_argument('--images', action='store_true')
    args.add_argument('--date', type=datetime.date.fromisoformat, default=datetime.date.today())
    args = args.parse_args()

    page = args.folder / 'index.html'
    text = page.read_text()
    found = set(re.findall(r'/releases/(?:download|tag)/v(\d+\.\d+\.\d+)', text))
    if len(found) != 1:
        sys.exit(f'{page}: one version expected in the links, found {sorted(found)}')
    old = found.pop()
    text, versions = re.subn(rf'(?<![\d.]){re.escape(old)}(?![\d.]*\d)', args.version, text)

    d = args.date
    text, en = re.subn(rf'\b(?:{"|".join(EN)}) \d{{1,2}}, \d{{4}}', f'{EN[d.month - 1]} {d.day}, {d.year}', text)
    text, it = re.subn(rf'\b\d{{1,2}} (?:{"|".join(IT)}) \d{{4}}', f'{d.day} {IT[d.month - 1]} {d.year}', text)
    if en != it or not en:
        sys.exit(f'{page}: {en} dates in English and {it} in Italian')
    if args.images:
        text = re.sub(r'(images/(?:icon\.png|preview\.jpg)\?v=)(\d+)', lambda m: m[1] + str(int(m[2]) + 1), text)
    page.write_text(text)
    print(f'{page}: {old} -> {args.version}, {versions} times; {en} dates in each language')


if __name__ == '__main__':
    main()
