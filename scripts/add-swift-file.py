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
        # Every new line goes right after the sibling's line, so branches that add files next to
        # different siblings merge without conflicts.
        sib_build = re.search(r'\t\t[0-9A-F]{24} /\* ' + re.escape(sibling) + r' in Sources \*/ = \{isa = PBXBuildFile;[^\n]*\n', text)
        text = text[:sib_build.end()] + f'\t\t{build} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_ref} /* {name} */; }};\n' + text[sib_build.end():]
        sib_ref = re.search(r'\t\t' + sibling_ref + r' /\* ' + re.escape(sibling) + r' \*/ = \{isa = PBXFileReference;[^\n]*\n', text)
        text = text[:sib_ref.end()] + f'\t\t{file_ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};\n' + text[sib_ref.end():]
        child = f'\t\t\t\t{sibling_ref} /* {sibling} */,\n'
        if text.count(child) != 1:
            sys.exit(f'{sibling}: group entry not found once')
        text = text.replace(child, child + f'\t\t\t\t{file_ref} /* {name} */,\n', 1)
        sib_source = re.search(r'\t\t\t\t[0-9A-F]{24} /\* ' + re.escape(sibling) + r' in Sources \*/,\n', text)
        text = text[:sib_source.end()] + f'\t\t\t\t{build} /* {name} in Sources */,\n' + text[sib_source.end():]
        print(f'{name}: added')
    PROJECT.write_text(text)


if __name__ == '__main__':
    main()
