"""Writes the release notes of a version as two small pages, English and Italian, for Sparkle.

    python3 scripts/release_notes.py <version> <notes.md> <folder>

The notes are the ones of the GitHub release: English, a line with `---`, Italian. They become
<folder>/<version>-en.html and <folder>/<version>-it.html, which go in Nami/notes/ of the site;
the appcast entry (scripts/appcast_item.py) points Sparkle's update window to them, one per
language. A GitHub release page would show in that window with GitHub's footer and an Assets list
that never finishes loading. Ported from Difform's Tools/release_notes.py.
Only what the notes use is understood: paragraphs, `- ` items, **bold** and `code`. The notes go
in as GitHub shows them: a `#` heading is left out, since the page has its own title, and
`&nbsp;` becomes a no-break space.
Author: Rocco Casadei, a.k.a. Roccobot
"""
import html
import re
import sys
from pathlib import Path

TITLES = {"en": "What's new in Nami {}", "it": "Le novità di Nami {}"}

PAGE = """<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>{title}</title>
<style>
  /* The download page's colors, light and dark, at the size of Sparkle's update window. */
  :root{{color-scheme:light dark;
    --bg:light-dark(#FAFBFC,#0F1622);--fg:light-dark(#172335,#EEF2F8);
    --muted:light-dark(#626E7F,#A3AFC0);--code:light-dark(#F1F4F8,#1C2738)}}
  html{{background:var(--bg);color:var(--fg)}}
  body{{margin:0 auto;max-width:42rem;padding:1rem 1.25rem 1.5rem;
    font:14px/1.5 system-ui,-apple-system,sans-serif}}
  h1{{font-size:1.15rem;margin:0 0 .75rem}}
  ul{{margin:0 0 1rem;padding-left:1.25rem}}
  li{{margin:.35rem 0;text-wrap:pretty}}
  p{{margin:.5rem 0;text-wrap:pretty}}
  p.small{{color:var(--muted);font-size:.9em}}
  .nw{{white-space:nowrap}}
  code{{font:.92em ui-monospace,Menlo,monospace;background:var(--code);padding:0 .25em;border-radius:3px}}
</style>
</head>
<body>
<h1>{title}</h1>
{body}
</body>
</html>
"""


NBSP = "\u00a0"


def tie(text: str) -> str:
    """Ties words with no-break spaces so that no word is left alone at either end of a sentence
    (Roccobot.md, 'Caratteri'), at any width of Sparkle's window: tying only the words of one or
    two letters left a sentence's first or last word alone on a line, a lone '-' or '+' on the
    last line, and a file extension at the start of one."""
    # A word of one or two letters is tied to the next one, and a menu path's › to both.
    text = re.sub(r"(?<!\w)(\w{1,2}) (?=\S)", "\\1" + NBSP, text)
    text = text.replace(" › ", NBSP + "›" + NBSP)
    # A sign with no letters (-, +, ✓, ⌘↩, ...)) is tied to the words on both sides.
    text = re.sub(r" ([^\w\s*]{1,6})(?= )", NBSP + "\\1", text)
    text = re.sub(r"(?<=[^\w\s*]) (?=\S)", lambda m: NBSP if _sign_before(text, m.start()) else " ", text)
    # A file extension (.jpg, .mp4) never starts a line.
    text = re.sub(r" (\.\w+)", NBSP + "\\1", text)
    # Each end of a sentence keeps tying words until the group is 10 characters or more: tying one
    # word only left 'Un clic' or 'in B.' alone at a line end. The space after the punctuation may
    # be tied already (a shortcut opening the next sentence), and stays as it is.
    parts = re.split(r"(?<=[.;:?!])([ \u00a0])", text)
    parts[::2] = [_tie_ends(sentence) for sentence in parts[::2]]
    return "".join(parts)


def _visible(unit: str) -> int:
    """The length of a group as it shows, without the Markdown marks."""
    return len(re.sub(r"[*`]", "", unit))


def _tie_ends(sentence: str) -> str:
    """Ties the first and the last words of a sentence until each group is 10 characters or more."""
    words = sentence.split(" ")
    while len(words) > 1 and _visible(words[0]) < 10:
        words[0:2] = [words[0] + NBSP + words[1]]
    while len(words) > 1 and _visible(words[-1]) < 10:
        words[-2:] = [words[-2] + NBSP + words[-1]]
    return " ".join(words)


def _sign_before(text: str, space: int) -> bool:
    """Whether the token that ends right before this space is a sign with no letters."""
    start = max(text.rfind(" ", 0, space), text.rfind(NBSP, 0, space)) + 1
    token = text[start:space]
    return 0 < len(token) <= 6 and not re.search(r"[\w*]", token)


def inline(text: str) -> str:
    text = tie(text.replace("&nbsp;", NBSP))
    out = html.escape(text, quote=False)
    # A hyphenated word never breaks at its hyphen ('line-' left alone at a line end).
    out = re.sub(r"\w+(?:-\w+)+", r'<span class="nw">\g<0></span>', out)
    out = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", out)
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", out)


def body(markdown: str) -> str:
    parts, items = [], []
    for line in markdown.strip().splitlines():
        line = line.strip()
        if line.startswith("#"):
            continue  # the page has its own title
        if line.startswith("- "):
            items.append(f"<li>{inline(line[2:])}</li>")
            continue
        if items:
            parts.append("<ul>\n" + "\n".join(items) + "\n</ul>")
            items = []
        if line:
            parts.append(f'<p class="small">{inline(line)}</p>')
    if items:
        parts.append("<ul>\n" + "\n".join(items) + "\n</ul>")
    return "\n".join(parts)


def pages(version: str, notes: str) -> dict:
    halves = re.split(r"\n-{3,}\n", notes.strip())
    if len(halves) != 2:
        raise SystemExit("The notes must be English, a line with ---, then Italian")
    return {lang: PAGE.format(lang=lang, title=TITLES[lang].format(version), body=body(text))
            for lang, text in zip(("en", "it"), halves)}


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    version, notes, folder = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit(f"Not a three-number version: {version!r}")
    folder.mkdir(parents=True, exist_ok=True)
    for lang, page in pages(version, notes.read_text(encoding="utf-8")).items():
        (folder / f"{version}-{lang}.html").write_text(page, encoding="utf-8")
        print(folder / f"{version}-{lang}.html")
