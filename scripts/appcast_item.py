"""Writes the appcast entry of a release, for Nami/appcast.xml of the site's repository.

    python3 scripts/appcast_item.py <version> <build> '<sign_update output>' [--into <appcast.xml>]

scripts/release.sh calls it after the notarized zip is ready. The sign_update output is the zip's
EdDSA signature and its length, as Sparkle's tool prints them (sparkle:edSignature="..."
length="..."). The zip is the asset of the GitHub release v<version>; the release notes are the two
pages scripts/release_notes.py writes for Nami/notes/ of the site.

Without --into the entry is printed. With --into it goes at the top of the appcast's channel,
newest first, and the script stops if the build number is not higher than the newest entry's:
Sparkle compares CFBundleVersion, so an entry with the same build number would never be offered.
Ported from Difform's Tools/appcast_item.py.
Author: Rocco Casadei, a.k.a. Roccobot
"""
import re
import sys
from email.utils import formatdate
from pathlib import Path

REPO = "https://github.com/Roccobot/Nami"
PROJECT = Path(__file__).resolve().parent.parent / "FlowVision.xcodeproj/project.pbxproj"
# The release notes as pages of the site, one per language (scripts/release_notes.py): Sparkle
# shows the one of the Mac's language, English otherwise.
NOTES = "https://roccobot.github.io/Nami/notes"


def minimum_system() -> str:
    """The oldest macOS the app opens on, as the project declares it in every configuration."""
    found = set(re.findall(r"MACOSX_DEPLOYMENT_TARGET = ([\d.]+);", PROJECT.read_text(encoding="utf-8")))
    if len(found) != 1:
        raise SystemExit(f"Not one MACOSX_DEPLOYMENT_TARGET in {PROJECT}: {sorted(found)}")
    return found.pop()


def item(version: str, build: str, signature: str) -> str:
    found = re.fullmatch(r'\s*sparkle:edSignature="([A-Za-z0-9+/=]+)"\s+length="(\d+)"\s*', signature)
    if not found:
        raise SystemExit(f"Not a sign_update output: {signature!r}")
    if not re.fullmatch(r"\d+\.\d+\.\d+", version) or not build.isdigit():
        raise SystemExit(f"Not a three-number version and a build number: {version!r} {build!r}")
    ed_signature, length = found.groups()
    url = f"{REPO}/releases/download/v{version}/Nami-{version}.zip"
    return f"""        <item>
            <title>Nami {version}</title>
            <pubDate>{formatdate(usegmt=True)}</pubDate>
            <sparkle:version>{build}</sparkle:version>
            <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>{minimum_system()}</sparkle:minimumSystemVersion>
            <sparkle:releaseNotesLink>{NOTES}/{version}-en.html</sparkle:releaseNotesLink>
            <sparkle:releaseNotesLink xml:lang="it">{NOTES}/{version}-it.html</sparkle:releaseNotesLink>
            <enclosure url="{url}" sparkle:edSignature="{ed_signature}" length="{length}" type="application/octet-stream"/>
        </item>"""


def insert(appcast: Path, entry: str, build: str) -> None:
    text = appcast.read_text(encoding="utf-8")
    builds = [int(b) for b in re.findall(r"<sparkle:version>(\d+)</sparkle:version>", text)]
    if builds and int(build) <= max(builds):
        raise SystemExit(f"Build {build} is not higher than {max(builds)}, the newest in {appcast}: raise CURRENT_PROJECT_VERSION")
    anchor = "        <language>en</language>\n"
    if text.count(anchor) != 1:
        raise SystemExit(f"No single <language> line in {appcast}")
    appcast.write_text(text.replace(anchor, anchor + entry + "\n", 1), encoding="utf-8")


if __name__ == "__main__":
    args = sys.argv[1:]
    target = None
    if len(args) == 5 and args[3] == "--into":
        target = Path(args[4])
        args = args[:3]
    if len(args) != 3:
        raise SystemExit(__doc__)
    entry = item(*args)
    if target:
        insert(target, entry, args[1])
        print(f"{target}: Nami {args[0]} added")
    else:
        print(entry)
