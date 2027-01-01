#!/usr/bin/env python3
"""Writes the texts of the editor, in English and in Italian.

Usage: python3 -I Tools/make_strings.py

The texts are in Tools/strings.json, where every key has its English and its Italian text. The
Localizable.strings files of the module are written from there, so the two languages always have the
same keys. It stops on a text that is missing, on placeholders that differ between the two languages,
and on a key that the code names and the file does not have.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / 'Sources/NamiAnnotateUI'
PLACEHOLDER = re.compile(r'%(?:\d+\$)?(?:l{0,2}[du]|@)')
NAMED = re.compile(r'T\.[tf]\("([A-Za-z.]+)"')


def escape(text):
    return text.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')


def main():
    texts = json.loads((ROOT / 'Tools/strings.json').read_text(encoding='utf-8'))['ui']
    for key, text in texts.items():
        if not text.get('en') or not text.get('it'):
            sys.exit(f'{key}: a language is missing')
        if sorted(PLACEHOLDER.findall(text['en'])) != sorted(PLACEHOLDER.findall(text['it'])):
            sys.exit(f'{key}: the placeholders of the two languages differ')
    for source in sorted(SOURCES.glob('*.swift')):
        for key in NAMED.findall(source.read_text(encoding='utf-8')):
            if key not in texts:
                sys.exit(f'{source.name}: {key} has no text')
    for language in ('en', 'it'):
        folder = SOURCES / 'Resources' / f'{language}.lproj'
        folder.mkdir(parents=True, exist_ok=True)
        lines = [f'"{escape(key)}" = "{escape(texts[key][language])}";\n' for key in sorted(texts)]
        (folder / 'Localizable.strings').write_text(''.join(lines), encoding='utf-8')
    print(f'{len(texts)} texts')


if __name__ == '__main__':
    main()
