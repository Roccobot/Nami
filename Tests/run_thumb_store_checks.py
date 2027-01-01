#!/usr/bin/env python3
"""macOS: python3 Tests/run_thumb_store_checks.py

Compile FlowVision/Sources/Common/ThumbStore.swift, the thumbnails kept on the disk, with
Tests/ThumbStoreChecks.swift, and run the checks in a temporary folder. A small disk image is made and
mounted there, out of the Finder's sight, because what is on one must not be kept.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nami-thumb-store-') as directory:
    directory = Path(directory).resolve()
    main = directory / 'main.swift'
    main.write_text((root / 'Tests/ThumbStoreChecks.swift').read_text())
    executable = directory / 'thumb-store-checks'
    subprocess.run(['xcrun', 'swiftc', '-O', '-module-cache-path', str(directory / 'ModuleCache'),
                    str(root / 'FlowVision/Sources/Common/PictureDecoder.swift'),
                    str(root / 'FlowVision/Sources/Common/ThumbStore.swift'), str(main), '-o', str(executable)], check=True)
    tree = directory / 'tree'
    tree.mkdir()
    image, mount = directory / 'private.dmg', directory / 'mount'
    mount.mkdir()
    subprocess.run(['hdiutil', 'create', '-quiet', '-size', '8m', '-fs', 'HFS+', '-volname', 'NamiChecks', str(image)], check=True)
    subprocess.run(['hdiutil', 'attach', '-quiet', '-nobrowse', '-noautoopen', '-mountpoint', str(mount), str(image)], check=True)
    try:
        code = subprocess.run([str(executable), str(tree), str(mount)]).returncode
    finally:
        subprocess.run(['hdiutil', 'detach', '-quiet', '-force', str(mount)], check=True)
    sys.exit(code)
