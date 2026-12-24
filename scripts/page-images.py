#!/usr/bin/env python3
"""Draw the icon and the link preview of the download page from a built app or a release zip.

Usage: ~/.venvs/df-playwright/bin/python scripts/page-images.py <Nami.app or Nami-x.y.z.zip> <folder of the page> [<output folder>]

Writes icon.png (256 px, as macOS shows it) and preview.jpg (1200 x 630, under 300 KB) in the output
folder, `images/` of the page when it is left out. The icon comes from the app's own .icns, the
window from images/hero-light-en.webp of the page. After writing into the page, raise the v= number
of both pictures in its index.html.
"""
import base64
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from playwright.sync_api import sync_playwright

PAGE = """<!doctype html><meta charset="utf-8"><style>
* { box-sizing: border-box; margin: 0 }
body { width: 1200px; height: 630px; overflow: hidden; background: linear-gradient(180deg, #fafbfc, #edf3fc);
  font-family: -apple-system, "SF Pro Display", "Helvetica Neue", sans-serif; color: #1b2b49; text-align: center }
.name { display: flex; justify-content: center; align-items: center; gap: 22px; padding-top: 44px }
.name img { width: 100px; height: 100px; filter: drop-shadow(0 8px 12px rgb(38 65 105 / 14%)) }
h1 { font-size: 100px; line-height: 112px; font-weight: 700; letter-spacing: -.045em }
p { margin-top: 2px; font-size: 30px; line-height: 44px; letter-spacing: -.01em; color: #626e7f }
.window { display: block; width: 960px; margin: 30px auto 0; border-radius: 12px; filter: drop-shadow(0 20px 28px rgb(38 65 105 / 18%)) }
</style><div class="name"><img src="ICON"><h1>Nami</h1></div>
<p>Browse images and videos on your Mac.</p><img class="window" src="WINDOW">"""


def data_url(kind, blob):
    return f'data:image/{kind};base64,{base64.b64encode(blob).decode()}'


def icon_file(source, folder):
    inside = 'Contents/Resources/AppIcon.icns'
    if source.suffix != '.zip':
        return source / inside
    with zipfile.ZipFile(source) as archive:
        return archive.extract(f'Nami.app/{inside}', folder)


def main():
    source, site = Path(sys.argv[1]), Path(sys.argv[2])
    out = Path(sys.argv[3]) if len(sys.argv) > 3 else site / 'images'
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temporary:
        iconset = Path(temporary) / 'icon.iconset'
        subprocess.run(['iconutil', '-c', 'iconset', '-o', iconset, icon_file(source, temporary)], check=True)
        icon = (iconset / 'icon_128x128@2x.png').read_bytes()
    (out / 'icon.png').write_bytes(icon)
    window = (site / 'images/hero-light-en.webp').read_bytes()
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        page = browser.new_page(viewport={'width': 1200, 'height': 630})
        page.set_content(PAGE.replace('ICON', data_url('png', icon)).replace('WINDOW', data_url('webp', window)))
        page.wait_for_function('[...document.images].every(i => i.complete && i.naturalWidth)')
        page.screenshot(path=out / 'preview.jpg', type='jpeg', quality=88)
        browser.close()
    size = (out / 'preview.jpg').stat().st_size
    print(f'icon.png {len(icon)} bytes, preview.jpg {size} bytes')
    if size >= 300_000:
        sys.exit('preview.jpg is over 300 KB')


if __name__ == '__main__':
    main()
