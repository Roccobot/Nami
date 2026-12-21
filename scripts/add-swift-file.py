#!/usr/bin/env python3
"""Add Swift files to the FlowVision target of FlowVision.xcodeproj.

Usage: scripts/add-swift-file.py <sibling.swift> <new.swift> [<new.swift> ...]

Each new file is placed in the same group as <sibling.swift> (an existing file in that folder),
gets a file reference and a build file, and joins the target's Sources phase. Files already in
the project are skipped.
"""
import hashlib
import re
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent / 'FlowVision.xcodeproj' / 'project.pbxproj'


def new_id(seed):
    return hashlib.sha1(seed.encode()).hexdigest()[:24].upper()


def main():
    sibling, names = sys.argv[1], sys.argv[2:]
    text = PROJECT.read_text()
    ref = re.search(r'\t\t([0-9A-F]{24}) /\* ' + re.escape(sibling) + r' \*/ = \{isa = PBXFileReference', text)
    if not ref:
        sys.exit(f'{sibling}: not in the project')
    sibling_ref = ref.group(1)
    for name in names:
        if f'/* {name} */ = {{isa = PBXFileReference' in text:
            print(f'{name}: already in the project')
            continue
        file_ref, build = new_id('ref:' + name), new_id('build:' + name)
        text = text.replace('/* End PBXBuildFile section */',
                            f'\t\t{build} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_ref} /* {name} */; }};\n/* End PBXBuildFile section */', 1)
        text = text.replace('/* End PBXFileReference section */',
                            f'\t\t{file_ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};\n/* End PBXFileReference section */', 1)
        child = f'\t\t\t\t{sibling_ref} /* {sibling} */,\n'
        if text.count(child) != 1:
            sys.exit(f'{sibling}: group entry not found once')
        text = text.replace(child, child + f'\t\t\t\t{file_ref} /* {name} */,\n', 1)
        phase = re.search(r'isa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = \d+;\n\t\t\tfiles = \(\n', text)
        text = text[:phase.end()] + f'\t\t\t\t{build} /* {name} in Sources */,\n' + text[phase.end():]
        print(f'{name}: added')
    PROJECT.write_text(text)


if __name__ == '__main__':
    main()
