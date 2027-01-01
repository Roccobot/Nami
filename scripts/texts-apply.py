#!/usr/bin/env python3
"""Bring the owner's revisions from the texts page into the string catalogs and the texts of the modules.

Usage: scripts/texts-apply.py <folder with one JSON file per revision> [--write]

Each file is a document of the page's `revisions` collection: `keys` ("Table|key"), `base` (the
Italian text the owner was looking at), `it` (the revised text) and `note`. Without --write it only
says what would change. A revision whose placeholders differ from the English text, or whose base is
no longer the text in the app, is listed and left out. The texts of a module (Convert, Edit/Annotate)
go into its own file, and its Localizable.strings are written again from there.
"""
import importlib.util
import json
import re
import subprocess
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location('texts_build', Path(__file__).with_name('texts-build.py'))
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)
PLACEHOLDER = re.compile(r'%(?:\d+\$)?(?:\.\d+)?(?:l{0,2}[dufx]|@|%)')


def main():
    folder, write = Path(sys.argv[1]), '--write' in sys.argv
    catalogs = {name: json.loads(path.read_text()) for name, path in build.CATALOGS.items() if path.exists()}
    modules = {package: json.loads(build.module_texts(package).read_text(encoding='utf-8')) for package, _ in build.MODULE_TABLES.values()}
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
            in_module = table in build.MODULE_TABLES
            if in_module:
                package, section = build.MODULE_TABLES[table]
                entry = modules[package][section].get(key)
                current, english = (entry['it'], entry['en']) if entry else (None, None)
            else:
                entry = catalogs.get(table, {}).get('strings', {}).get(key)
                current, english = (build.text_of(entry, 'it'), build.text_of(entry, 'en')) if entry else (None, None)
            if current == doc['it']:
                continue
            if current != doc['base']:
                skipped.append(f"{name}: the text in the app is now {current!r}")
                continue
            if sorted(PLACEHOLDER.findall(doc['it'])) != sorted(PLACEHOLDER.findall(english)):
                skipped.append(f"{name}: placeholders differ in {doc['it']!r}")
                continue
            if in_module:
                entry['it'] = doc['it']
            else:
                entry['localizations']['it']['stringUnit'] = {'state': 'translated', 'value': doc['it']}
            print(f"{name}\n  - {doc['base']}\n  + {doc['it']}")
            changed += 1
            touched.add(table)
    if write:
        for package in sorted({build.MODULE_TABLES[table][0] for table in touched & set(build.MODULE_TABLES)}):
            build.module_texts(package).write_text(json.dumps(modules[package], ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
            subprocess.run([sys.executable, '-I', str(build.PACKAGES / package / 'Tools/make_strings.py')], check=True)
        for name in touched - set(build.MODULE_TABLES):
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
