#!/usr/bin/env python3
"""Checks that every text the Swift code asks for is in the catalog, in English and in Italian.

A key that differs from the catalog by one character, such as a no-break space, shows its English
text in every language, and nothing else says so."""
import json
import re
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
catalog = json.loads((root / 'FlowVision/Resources/Localizable.xcstrings').read_text())['strings']
names = subprocess.run(['git', 'ls-files', '-z', 'FlowVision/Sources'], cwd=root, check=True, capture_output=True, text=True).stdout.split('\0')
escapes = {'n': '\n', 't': '\t', '"': '"', "'": "'", '\\': '\\'}


def plain(text):
    return re.sub(r'\\(?:u\{([0-9A-Fa-f]+)\}|(.))', lambda m: chr(int(m[1], 16)) if m[1] else escapes.get(m[2], m[0]), text)


used, wrong = set(), []
for name in (name for name in names if name.endswith('.swift') and (root / name).is_file()):
    for found in re.finditer(r'NSLocalizedString\(\s*"((?:[^"\\]|\\.)*)"', (root / name).read_text()):
        key = plain(found[1])
        used.add(key)
        if key not in catalog:
            wrong.append(f'{name}: not in the catalog: {ascii(key)}')
for key in sorted(used & set(catalog)):
    for language in ('en', 'it'):
        entry = catalog[key].get('localizations', {}).get(language, {})
        if not entry.get('stringUnit', {}).get('value') and 'variations' not in entry:
            wrong.append(f'no text in {language}: {ascii(key)}')
print('\n'.join(wrong + [f'done: {len(used)} texts, {len(wrong)} wrong']))
sys.exit(1 if wrong else 0)
