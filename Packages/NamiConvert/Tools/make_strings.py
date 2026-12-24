#!/usr/bin/env python3
"""Writes the texts of the module, in English and in Italian.

Usage: python3 -I Tools/make_strings.py

The texts are in Tools/strings.json: "core" has the messages of the engine, "ui" the texts of the
window, and every key has its English and its Italian text. The Localizable.strings files of the two
targets are written from there, so the two languages always have the same keys. It stops on a text
that is missing, or whose placeholders differ between the two languages.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TARGETS = {'core': 'Sources/NamiConvertCore/Resources', 'ui': 'Sources/NamiConvertUI/Resources'}
PLACEHOLDER = re.compile(r'%(?:\d+\$)?(?:l{0,2}[du]|@)')


def escape(text):
    return text.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')


def main():
    data = json.loads((ROOT / 'Tools/strings.json').read_text(encoding='utf-8'))
    for part, folder in TARGETS.items():
        texts = data[part]
        for key, text in texts.items():
            if not text.get('en') or not text.get('it'):
                sys.exit(f'{part} {key}: a language is missing')
            if sorted(PLACEHOLDER.findall(text['en'])) != sorted(PLACEHOLDER.findall(text['it'])):
                sys.exit(f'{part} {key}: the placeholders of the two languages differ')
        for language in ('en', 'it'):
            lines = [f'"{escape(key)}" = "{escape(texts[key][language])}";\n' for key in sorted(texts)]
            (ROOT / folder / f'{language}.lproj/Localizable.strings').write_text(''.join(lines), encoding='utf-8')
        print(f'{part}: {len(texts)} texts')


if __name__ == '__main__':
    main()
