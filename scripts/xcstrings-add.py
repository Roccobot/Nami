#!/usr/bin/env python3
"""Add or update strings in an .xcstrings catalog, keeping Xcode's file format.

Usage: scripts/xcstrings-add.py <catalog> <entries.json>

entries.json maps each key to {"comment": ..., "en": ..., "it": ...}; the English value
defaults to the key. Existing entries get the new values; their other fields stay.
"""
import json
import sys
from pathlib import Path


def dump(data):
    # Xcode writes two-space indentation, ' : ' between key and value and a final newline.
    return json.dumps(data, indent=2, ensure_ascii=False, separators=(',', ' : ')) + '\n'


def main():
    catalog, entries = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text())
    original = catalog.read_text()
    data = json.loads(original)
    if dump(data) != original:
        sys.exit(f'{catalog}: the format would change; not touching it')
    strings = data['strings']
    for key, value in entries.items():
        if key not in strings:
            # Xcode orders keys roughly without case; a new key goes before the first that follows
            # it, and Xcode settles the exact place the next time it saves the catalog.
            items = list(strings.items())
            at = next((i for i, (k, _) in enumerate(items) if k.casefold() > key.casefold()), len(items))
            items.insert(at, (key, {}))
            strings = dict(items)
            data['strings'] = strings
        entry = strings[key]
        if value.get('comment'):
            entry['comment'] = value['comment']
        locs = entry.setdefault('localizations', {})
        for lang in ('en', 'it'):
            text = value.get(lang, key if lang == 'en' else None)
            if text is not None:
                locs[lang] = {'stringUnit': {'state': 'translated', 'value': text}}
        entry['localizations'] = dict(sorted(locs.items()))
        strings[key] = dict(sorted(entry.items()))
    catalog.write_text(dump(data))
    print(f'{catalog}: {len(entries)} entries written')


if __name__ == '__main__':
    main()
