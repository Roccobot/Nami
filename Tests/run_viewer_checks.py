#!/usr/bin/env python3
"""macOS: python3 Tests/run_viewer_checks.py [image ...]

Compile the app's own files for the large view that need no window (ImageFacts, LargeImagePan,
LargeImageZoom, TransparencyChecker, ImageNavigator, HistoryMenuDelegate) with Tests/ViewerChecks.swift, and run the checks. Images given on the
command line are read too, to see which checkerboard they get. No app, window or network.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
sources = [root / 'FlowVision/Sources' / name for name in
           ('Common/ImageFacts.swift', 'Common/LargeImagePan.swift', 'Common/LargeImageZoom.swift', 'Views/TransparencyChecker.swift',
            'Views/ImageNavigator.swift',
            'ViewControllerExtension/HistoryMenuDelegate.swift')]
with tempfile.TemporaryDirectory(prefix='nami-viewer-checks-') as directory:
    directory = Path(directory)
    main = directory / 'main.swift'
    main.write_text((root / 'Tests/ViewerChecks.swift').read_text())
    executable = directory / 'viewer-checks'
    subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(directory / 'ModuleCache'), *map(str, sources), str(main), '-o', str(executable)], check=True)
    sys.exit(subprocess.run([str(executable), *sys.argv[1:]]).returncode)
