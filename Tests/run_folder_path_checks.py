#!/usr/bin/env python3
"""macOS: python3 Tests/run_folder_path_checks.py

Compile FlowVision/Sources/Common/FolderPath.swift, which reads what is typed in the field of Go to
Folder..., with Tests/FolderPathChecks.swift, and run the checks in a tree of folders made for them.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nami-folder-path-') as directory:
    directory = Path(directory).resolve()
    main = directory / 'main.swift'
    main.write_text((root / 'Tests/FolderPathChecks.swift').read_text())
    executable = directory / 'folder-path-checks'
    subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(directory / 'ModuleCache'),
                    str(root / 'FlowVision/Sources/Common/FolderPath.swift'), str(main), '-o', str(executable)], check=True)
    tree = directory / 'tree'
    tree.mkdir()
    sys.exit(subprocess.run([str(executable), str(tree)]).returncode)
