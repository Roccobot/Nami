#!/usr/bin/env python3
"""macOS: python3 Tests/run_safe_files_regression.py

Compile the production SafeFiles.swift on its own and try it on files made for the test: names,
renames stopped at every step, replacements that fail, a small disk image as the second volume.
Everything lives in a temporary folder, deleted at the end.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nami-safe-files-') as directory:
    directory = Path(directory).resolve()
    source = directory / 'main.swift'
    source.write_text('import Foundation\n' + (root / 'Tests/SafeFilesRegression.swift').read_text())
    executable = directory / 'safe-files-regression'
    subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(directory / 'ModuleCache'),
                    str(root / 'FlowVision/Sources/Common/SafeFiles.swift'), str(source), '-o', str(executable)], check=True)
    work, volume, image = directory / 'work', directory / 'volume', directory / 'volume.dmg'
    work.mkdir()
    volume.mkdir()
    subprocess.run(['hdiutil', 'create', '-quiet', '-size', '32m', '-fs', 'Case-sensitive APFS', '-volname', 'NamiTest', str(image)], check=True)
    subprocess.run(['hdiutil', 'attach', '-quiet', '-nobrowse', '-mountpoint', str(volume), str(image)], check=True)
    try:
        result = subprocess.run([str(executable), str(work), str(volume)])
    finally:
        subprocess.run(['hdiutil', 'detach', '-quiet', '-force', str(volume)], check=True)
        subprocess.run(['chflags', '-R', 'nouchg', str(work)], check=False)
        subprocess.run(['chmod', '-R', 'u+rwX', str(work)], check=False)
sys.exit(result.returncode)
