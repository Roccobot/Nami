#!/usr/bin/env python3
"""Bring the owner's revisions from the texts page into the string catalogs.

Usage: scripts/texts-apply.py <folder with one JSON file per revision> [--write]

Each file is a document of the page's `revisions` collection: `keys` ("Table|key"), `base` (the
Italian text the owner was looking at), `it` (the revised text) and `note`. Without --write it only
says what would change. A revision whose placeholders differ from the English text, or whose base is
no longer the text in the app, is listed and left out.
"""
import importlib.util
import json
import re
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location('texts_build', Path(__file__).with_name('texts-build.py'))
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)
PLACEHOLDER = re.compile(r'%(?:\d+\$)?(?:\.\d+)?(?:l{0,2}[dufx]|@|%)')


def main():
    folder, write = Path(sys.argv[1]), '--write' in sys.argv
    catalogs = {name: json.loads(path.read_text()) for name, path in build.CATALOGS.items() if path.exists()}
    changed, touched, skipped, notes = 0, set(), [], []
    for file in sorted(folder.rglob('*.json')):
        doc = json.loads(file.read_text())
        doc = doc.get('data', doc)
        if doc.get('note'):
            notes.append((doc['base'], doc['note']))
        if doc.get('it', doc['base']) == doc['base']:
            continue
        for name in doc['keys']:
            table, key = name.split('|', 1)
            entry = catalogs.get(table, {}).get('strings', {}).get(key)
            current = entry and build.text_of(entry, 'it')
            if current == doc['it']:
                continue
            if current != doc['base']:
                skipped.append(f"{name}: the text in the app is now {current!r}")
                continue
            if sorted(PLACEHOLDER.findall(doc['it'])) != sorted(PLACEHOLDER.findall(build.text_of(entry, 'en'))):
                skipped.append(f"{name}: placeholders differ in {doc['it']!r}")
                continue
            entry['localizations']['it']['stringUnit'] = {'state': 'translated', 'value': doc['it']}
            print(f"{name}\n  - {doc['base']}\n  + {doc['it']}")
            changed += 1
            touched.add(table)
    if write:
        for name in touched:
            path = build.CATALOGS[name]
            # The catalogs saved by Xcode have no final newline, the others do: each keeps its own.
            end = '\n' if path.read_text().endswith('\n') else ''
            path.write_text(json.dumps(catalogs[name], ensure_ascii=False, indent=2, separators=(',', ' : ')) + end)
    print(f"{changed} keys {'changed' if write else 'to change'}, {len(skipped)} left out")
    for line in skipped:
        print('  !', line)
    for base, note in notes:
        print(f'  note on {base!r}: {note}')


if __name__ == '__main__':
    main()
