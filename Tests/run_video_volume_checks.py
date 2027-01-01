#!/usr/bin/env python3
"""macOS: python3 Tests/run_video_volume_checks.py

Compile Views/VideoVolume.swift with Tests/VideoVolumeChecks.swift, and measure what it does to a tone
at 100%, 150% and 200%, and above. No app, window, network or sound; a few seconds.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nami-video-volume-') as directory:
    directory = Path(directory)
    main = directory / 'main.swift'
    main.write_text((root / 'Tests/VideoVolumeChecks.swift').read_text())
    executable = directory / 'video-volume-checks'
    subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(directory / 'ModuleCache'), str(root / 'FlowVision/Sources/Views/VideoVolume.swift'), str(main), '-o', str(executable)], check=True)
    sys.exit(subprocess.run([str(executable), str(directory)]).returncode)
