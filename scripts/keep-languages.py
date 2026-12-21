#!/usr/bin/env python3
"""Keep only English and Italian in Nami's string catalogs.

FlowVision ships many languages; Nami keeps en and it. This drops every other localization
from each .xcstrings catalog under FlowVision/, keeping Xcode's formatting, so that a merge
from FlowVision that brings translations back is cleaned with one command. Running it again
changes nothing. knownRegions in the project and the language menu in
GeneralSettingsViewController.swift list the same two languages.
"""
import glob
import json
import os

KEEP = {"en", "it"}

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
for path in sorted(glob.glob("FlowVision/**/*.xcstrings", recursive=True)):
    with open(path, encoding="utf-8") as f:
        raw = f.read()
    data = json.loads(raw)
    removed = 0
    for entry in data["strings"].values():
        localizations = entry.get("localizations", {})
        for lang in [lang for lang in localizations if lang not in KEEP]:
            del localizations[lang]
            removed += 1
    if removed:
        out = json.dumps(data, indent=2, ensure_ascii=False, separators=(",", " : "))
        if raw.endswith("\n"):
            out += "\n"
        with open(path, "w", encoding="utf-8") as f:
            f.write(out)
    print(f"{removed:6d}  {path}")
