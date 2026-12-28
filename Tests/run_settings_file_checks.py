#!/usr/bin/env python3
"""macOS: python3 Tests/run_settings_file_checks.py

Two checks on the file of the settings (FlowVision/Sources/Common/SettingsFile.swift):

1. Every key of the preferences that the sources of Nami use is either a setting, which the
   file carries, or one of the preferences that are declared not to be settings. A new
   preference that is in neither list stops the check.
2. The production SettingsFile.swift, compiled on its own, writes and reads a file: paths,
   kinds of values, files that are refused, what a file can and cannot change.
"""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
sources = root / 'FlowVision/Sources'
settings_file = sources / 'Common/SettingsFile.swift'


def declared(name, text):
    """The keys of the dictionary `static let <name>` in SettingsFile.swift."""
    body = re.search(r'static let ' + name + r'\b[^=]*= \[(.*?)\n    \]|static let ' + name + r'\b[^=]*= \[(.*?)\]\n', text, re.S)
    return set(re.findall(r'"([^"]+)":', body.group(1) or body.group(2)))


text = settings_file.read_text()
kinds, families = declared('kinds', text), declared('families', text)
not_settings, not_prefixes = declared('notSettings', text), declared('notSettingsPrefixes', text)

used = {}
for path in sorted(sources.rglob('*.swift')):
    if path == settings_file:
        continue
    code = path.read_text()
    if 'UserDefaults' not in code:
        continue
    keys = set()
    for line in code.splitlines():
        if line.strip().startswith('//'):
            continue
        # A literal key in a call on the preferences
        if re.search(r'\b(UserDefaults\.standard|defaults)\b', line):
            keys.update(re.findall(r'forKey: *"([^"]+)"', line))
        # The name of a layout profile
        keys.update(re.findall(r'withKey: *"([^"]+)"', line))
        # A key kept in a constant that a call on the preferences of this file names
        for name, value in re.findall(r'\bstatic let (\w+) *= *"([^"]+)"', line):
            if re.search(r'forKey: *(\w+\.)?' + name + r'\b', code):
                keys.add(value)
    for key in keys:
        used.setdefault(key.split('\\(')[0], set()).add(path.name)

unknown = []
for key, files in sorted(used.items()):
    known = (key in kinds or key in not_settings
             or any(key.startswith(prefix) for prefix in families | not_prefixes))
    if not known:
        unknown.append(f'  {key}  ({", ".join(sorted(files))})')
if unknown:
    print('FAILED keys of the preferences that SettingsFile.swift does not know:')
    print('\n'.join(unknown))
    print('Add each one to `kinds` when it is a setting, to `notSettings` when it is not.')
    sys.exit(1)
print(f'ok     keys of the preferences in the sources: {len(used)}, all known '
      f'({len(kinds)} settings, {len(not_settings) + len(not_prefixes)} declared not to be)', flush=True)

with tempfile.TemporaryDirectory(prefix='nami-settings-file-') as directory:
    directory = Path(directory).resolve()
    source = directory / 'main.swift'
    source.write_text('import Foundation\n' + (root / 'Tests/SettingsFileChecks.swift').read_text())
    executable = directory / 'settings-file-checks'
    subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(directory / 'ModuleCache'),
                    str(settings_file), str(source), '-o', str(executable)], check=True)
    result = subprocess.run([str(executable)])
sys.exit(result.returncode)
