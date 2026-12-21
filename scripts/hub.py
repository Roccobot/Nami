"""Where the hub's shared scripts are: Roccobot/roccobot.github.io, `.memo/scripts/`.

Since `Attrezzi` (2026-11-07) `browser.py`, `icon-check.py`, `icon-round.py` and `i18n-check.py`
live in the hub and serve every Android app, not as copies in each repo. A tool of this repo finds
them in the same two places the git hooks look (`.githooks/pre-commit`): the hub cloned next to this
repo, or, on GitHub, the `.roccobot-hub` folder that the workflow checks out (like the hub's own
`dependencies.yml`).

Use, from a tool of this folder (run as a script, so this folder is on `sys.path`):
    import hub
    _spec = importlib.util.spec_from_file_location('browser', hub.script('browser.py'))

Author: Rocco Casadei, a.k.a. Roccobot
"""
import pathlib
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
PLACES = (REPO / '.roccobot-hub', REPO.parent / 'roccobot.github.io')


def script(name):
    """The path of a shared script of the hub; stops with a message when no hub is found."""
    for place in PLACES:
        path = place / '.memo' / 'scripts' / name
        if path.is_file():
            return path
    sys.exit(f'{name} vive nell\'hub (roccobot.github.io/.memo/scripts), che non è clonato accanto '
             f'a questo repo né in {PLACES[0]}')
