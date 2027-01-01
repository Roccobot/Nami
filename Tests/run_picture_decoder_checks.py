#!/usr/bin/env python3
"""macOS: python3 Tests/run_picture_decoder_checks.py [an AVIF file]

Compile FlowVision/Sources/Common/PictureDecoder.swift, which reads once the pictures that take long, with
Tests/PictureDecoderChecks.swift, and run the checks. With a file, also read that one and say how long it takes.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nami-picture-decoder-') as directory:
    directory = Path(directory).resolve()
    main = directory / 'main.swift'
    main.write_text((root / 'Tests/PictureDecoderChecks.swift').read_text())
    executable = directory / 'picture-decoder-checks'
    subprocess.run(['xcrun', 'swiftc', '-O', '-module-cache-path', str(directory / 'ModuleCache'),
                    str(root / 'FlowVision/Sources/Common/PictureDecoder.swift'), str(main), '-o', str(executable)], check=True)
    tree = directory / 'tree'
    tree.mkdir()
    sys.exit(subprocess.run([str(executable), str(tree), *sys.argv[1:2]]).returncode)
