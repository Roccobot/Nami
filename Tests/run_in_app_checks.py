#!/usr/bin/env python3
"""macOS: python3 Tests/run_in_app_checks.py

Build a throwaway copy of the app with Tests/InAppChecks.swift, Tests/InAppInterfaceChecks.swift,
Tests/InAppVideoChecks.swift, Tests/InAppWindowChecks.swift, Tests/InAppPanelChecks.swift and
Tests/InAppAnnotateChecks.swift inside and let it drive its own large view: a photo, a video and an
SVG must keep their place, zoom and rotation while the folder they come from changes. It also opens
the conversion window on a selection and converts a drawing and two photos to WebP and to JPEG XL,
and it checks the windows and the texts of the interface file and what is around the pictures: title
bar, tabs, status bar, path field, Information window, answers to the pointer, alerts, menus, and
the window of Edit/Annotate. The copy, in build/in-app (ignored by git), differs from the app in a
few lines: its windows are invisible, it has no Dock icon and it does not look for updates. Nothing
appears on screen and nothing is clicked; it draws its own samples and quits by itself.

About ten minutes, plus the first build. The copy signs and stores its preferences as
NamiDbg, the Debug app of scripts/debug-build.sh, which must be closed.

  --window <folder>    checks the conversion window alone, in depth: pictures of its lists, panels
                       and formats in the folder, and the questions asked while a batch is running
                       (they are on screen for an instant)
  --pictures <folder>  also saves in the folder the pictures of the rename window, of the settings
                       window, of the icons of the views, of the checkerboard of an SVG and of a PNG
                       over each background, of the name of an artboard, of the preview panel that
                       the Finder service opens, of every window with all the marks of the pointer,
                       of the title, of the path field, of the Information window and of the window of
                       Edit/Annotate
  --files <folder>     also says how long each of the pictures in the folder takes to open and to zoom
  --only <names>       runs only these parts, separated by commas, as in --only settings,scrolls;
                       the names are at the top of the Swift files
  --build              only builds the copy, without starting it
  --language en|it     the language of the copy, otherwise the one Nami has on this Mac
  --service-launch     instead of the checks above, starts the copy as macOS starts an app to run
                       one of its services (Tests/ServiceLaunch.swift): the preview panel of the
                       Finder service must come alone, and closing it must quit the app
"""
from pathlib import Path
import argparse
import shutil
import subprocess
import sys
import tempfile
import time

root = Path(__file__).resolve().parents[1]
copy = root / 'build/in-app/Nami'
app = copy / 'build/DerivedData/Build/Products/Debug/NamiDbg.app'
beside = ('BTree', 'Settings')  # the project looks for them next to the clone
register = '/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'
lock = root.parent / 'roccobot.github.io/.memo/scripts/buildlock.sh'  # one heavy build at a time, on Roccobot's Mac
limit = 900  # seconds
checks = ('InAppChecks.swift', 'InAppInterfaceChecks.swift', 'InAppVideoChecks.swift', 'InAppWindowChecks.swift', 'InAppPanelChecks.swift', 'InAppAnnotateChecks.swift', 'InAppSpeedChecks.swift')  # added to the copy

options = argparse.ArgumentParser()
options.add_argument('--window', type=Path)
options.add_argument('--pictures', type=Path)
options.add_argument('--files', type=Path)
options.add_argument('--only')
options.add_argument('--language', choices=('en', 'it'))
options.add_argument('--service-launch', action='store_true')
options.add_argument('--build', action='store_true')
options = options.parse_args()

# What the copy changes, as (text of the app, text of the copy): a text not found once stops the run.
edits = {
    'FlowVision/Sources/WindowController.swift': [
        ('        super.windowDidLoad()\n',
         '        super.windowDidLoad()\n        window?.alphaValue = 0\n        window?.ignoresMouseEvents = true\n')],
    'FlowVision/Sources/Views/FinderPreview.swift': [
        ('            panel.orderFrontRegardless()\n            panel.makeKey()\n            NSApp.activate(ignoringOtherApps: true)\n',
         '            panel.alphaValue = 0\n            panel.ignoresMouseEvents = true\n            panel.orderFront(nil)\n')],
    'FlowVision/Sources/Views/ScandaglioWindow.swift': [
        ('        controller.showWindow(nil)\n        window.makeKeyAndOrderFront(nil)\n        return window\n',
         '        window.alphaValue = 0\n        window.ignoresMouseEvents = true\n        controller.showWindow(nil)\n        return window\n')],
    'FlowVision/Sources/Views/CustomProfileView.swift': [
        ('    parentWindow.beginSheet(profileOptionsWindow) { response in\n',
         '    profileOptionsWindow.alphaValue = 0\n    profileOptionsWindow.ignoresMouseEvents = true\n'
         '    parentWindow.beginSheet(profileOptionsWindow) { response in\n')],
    'FlowVision/Sources/AppDelegate.swift': [
        ('    func applicationWillFinishLaunching(_ aNotification: Notification) {\n',
         '    func applicationWillFinishLaunching(_ aNotification: Notification) {\n        NSApp.setActivationPolicy(.accessory)\n'),
        ('        Updater.shared.start()\n', ''),
        ('        if FinderPreview.shared.holdsLaunch(openAsUsual: { [weak self] in _ = self?.createNewWindow() }) { return }\n',
         '        if FinderPreview.shared.holdsLaunch(openAsUsual: { [weak self] in _ = self?.createNewWindow() }) {\n'
         '            InAppChecks.serviceLaunch()\n            return\n        }\n'),
        ('        if !reopenTabsAfterRelaunch() && windowControllers.count == 0 {\n            _ = createNewWindow()\n        }\n',
         '        InAppChecks.run { self.createNewWindow(InAppChecks.folder.absoluteString) }\n')],
    'FlowVision/Sources/SettingsViews/ThumbStoreOptions.swift': [
        ("root: place.appendingPathComponent(\"Thumbnails\", isDirectory: true)",
         "root: (ProcessInfo.processInfo.environment[\"NAMI_CHECKS_FOLDER\"].map { URL(fileURLWithPath: $0).deletingLastPathComponent() } ?? place).appendingPathComponent(\"Thumbnails\", isDirectory: true)")],
    'FlowVision/Sources/BatchConvert.swift': [
        ('        self.controller = controller\n        return controller\n',
         '        controller.window?.alphaValue = 0\n        controller.window?.ignoresMouseEvents = true\n        self.controller = controller\n        return controller\n')],
    'FlowVision/Sources/Annotate.swift': [
        ('        controllers.append(controller)\n        return controller\n',
         '        controller.window?.alphaValue = 0\n        controller.window?.ignoresMouseEvents = true\n        controllers.append(controller)\n        return controller\n')],
}


def update(target, data):
    """Writes only what changed, so that the next build starts from the last one."""
    if not target.is_file() or target.read_bytes() != data:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)


def make_copy():
    copy.mkdir(parents=True, exist_ok=True)
    for name in beside:
        if not (copy.parent / name).is_symlink():
            (copy.parent / name).symlink_to(root.parent / name)
    names = subprocess.run(['git', 'ls-files', '-z'], cwd=root, check=True, capture_output=True, text=True).stdout.split('\0')
    names = {name for name in names if name and (root / name).exists()}
    listed = copy / 'files.txt'
    if listed.is_file():
        for name in set(listed.read_text().split('\0')) - names:
            (copy / name).unlink(missing_ok=True)
    for name in sorted(names):
        source, target = root / name, copy / name
        if source.is_symlink():
            if not target.is_symlink():
                target.parent.mkdir(parents=True, exist_ok=True)
                target.symlink_to(source.readlink())
            continue
        data = source.read_bytes()
        for old, new in edits.get(name, []):
            if data.count(old.encode()) != 1:
                sys.exit(f'{name}: this text must be there once, update the edits:\n{old}')
            data = data.replace(old.encode(), new.encode())
        update(target, data)
        shutil.copymode(source, target)
    listed.write_text('\0'.join(sorted(names)))
    for name in checks:
        update(copy / 'FlowVision/Sources/ViewControllerExtension' / name, (root / 'Tests' / name).read_bytes())
        subprocess.run([sys.executable, 'scripts/add-swift-file.py', 'KeepSelection.swift', name], cwd=copy, check=True, stdout=subprocess.DEVNULL)


def running(pattern, *options):
    return subprocess.run(['pgrep', *options, pattern], capture_output=True, text=True).stdout.split()


if running('NamiDbg', '-x'):
    sys.exit('NamiDbg is open: quit it first, the copy shares its preferences.')
make_copy()
build = subprocess.run([*([lock] if lock.is_file() else []), 'scripts/debug-build.sh'], cwd=copy, capture_output=True, text=True)
if build.returncode:
    errors = [line for line in (build.stdout + build.stderr).splitlines() if 'error:' in line]
    sys.exit('\n'.join(errors or [build.stderr[-2000:]]))
if options.build:
    sys.exit()
quits = True  # only --service-launch expects the app to quit by itself
with tempfile.TemporaryDirectory(prefix='nami-in-app-') as directory:
    directory = Path(directory).resolve()
    report = directory / 'report.txt'
    values = {'FOLDER': directory / 'folder', 'SAMPLES': directory / 'samples', 'REPORT': report,
              'VIDEO': root / 'Tests/Fixtures/videos/vp9.webm'}
    if options.window:
        values['WINDOW'] = options.window.resolve()
    if options.pictures:
        values['PICTURES'] = options.pictures.resolve()
    if options.files:
        values['FILES'] = options.files.resolve()
    if options.only:
        values['ONLY'] = options.only
    language = ['--args', '-AppleLanguages', f'({options.language})'] if options.language else []
    if options.service_launch:
        subprocess.run([*([lock] if lock.is_file() else []), 'swift', root / 'Tests/ServiceLaunch.swift', app, *(f'NAMI_CHECKS_{name}={value}' for name, value in values.items())], check=True)
    else:
        subprocess.run(['open', '-g', '-n', '-a', app, *(part for name, value in values.items() for part in ('--env', f'NAMI_CHECKS_{name}={value}')), *language], check=True)
    end, text = time.time() + limit, ''
    while time.time() < end and 'done: ' not in text:
        time.sleep(0.5)
        text = report.read_text() if report.is_file() else ''
        if text and not running(str(app), '-f'):
            break  # it quit, or stopped halfway
    time.sleep(1.5)
    text = report.read_text() if report.is_file() else ''
    if options.service_launch and 'done: ' in text:
        # The checks end by closing the panel, the last window: the app must quit by itself
        end = time.time() + 6
        while time.time() < end and running(str(app), '-f'):
            time.sleep(0.25)
        quits = not running(str(app), '-f')
        text += ('  ok      ' if quits else '  FAILED  ') + 'service launch: closing the panel quits the app\n'
    for process in running(str(app), '-f'):
        subprocess.run(['kill', process])
subprocess.run([register, '-u', app])  # or the Finder would ask the extensions of the copy for its previews
print(text, end='')
if 'done: ' not in text:
    sys.exit('The checks did not reach the end.')
sys.exit(0 if ', 0 failed' in text and quits else 1)
