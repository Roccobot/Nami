#!/usr/bin/env python3
"""macOS: python3 Tests/run_video_tools_checks.py

Compile FFmpegKit.swift and the functions of ImageProcess.swift and ScandaglioVideo.swift that use
it with Tests/VideoToolsChecks.swift, and run them on Vendor/ffmpeg/nami-ffmpeg: a thumbnail, the
size, the date, the codecs and the metadata of a small video for each format of Tests/Fixtures/videos,
the copy that plays in the Finder preview (QuickLookVideo/VideoFile.swift) for MKV, WebM, FLV and WMV,
files with odd names or broken, runs that hang, print too much or are too many, and the limits of
the program (no other file can be reached, it ends with the app that launched it, no code for Intel).
No app, window or network; about ten seconds after the compilation.

  --program <file>         another program instead of the one in Vendor
  --time <folder>          only measures the thumbnails and the sizes of the videos of a folder
  --finder <app>           instead of the checks above, those of the Quick Look extensions inside
                           NamiDbg.app (scripts/debug-build.sh): macOS must ask them, and not
                           itself, for the thumbnails and the previews of MKV, WebM, FLV and WMV,
                           and go on by itself for MP4 and MOV. The app is registered meanwhile.
                           A second run soon after the first finds the previews but not the
                           thumbnails, because macOS remembers that nobody made them
  --make-samples <ffmpeg>  draws the videos missing from Tests/Fixtures/videos with a complete
                           FFmpeg: black for 0.4 seconds, then red, green, blue and white quarters.
                           Theora needs one with libtheora
"""
from pathlib import Path
import argparse
import hashlib
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import time

root = Path(__file__).resolve().parents[1]
videos = root / 'Tests/Fixtures/videos'
vendor = root / 'Vendor/ffmpeg'

# The options that make each sample, then what Nami must read in it: size, video and sound.
AAC, MP3, OPUS, NONE = ['-c:a', 'aac', '-b:a', '24k'], ['-c:a', 'libmp3lame', '-b:a', '32k'], ['-c:a', 'libopus', '-b:a', '24k'], ['-an']
H264, H265 = ['-c:v', 'libx264', '-pix_fmt', 'yuv420p'], ['-c:v', 'libx265', '-pix_fmt', 'yuv420p', '-x265-params', 'log-level=error:info=0']
AV1 = ['-c:v', 'libsvtav1', '-pix_fmt', 'yuv420p', '-svtav1-params', 'lp=1']
MPEG2 = ['-r', '25', '-c:v', 'mpeg2video']
samples = {
    'h264.mkv': (H264 + AAC, '160x96', 'H.264', 'AAC'),
    'hevc.mkv': (H265 + ['-c:a', 'ac3', '-b:a', '64k'], '160x96', 'H.265', 'AC-3'),
    'av1.mkv': (AV1 + OPUS, '192x128', 'AV1', 'Opus'),
    'mpeg4.mkv': (['-c:v', 'mpeg4'] + MP3, '160x96', 'MPEG-4', 'MP3'),
    'vp9.webm': (['-c:v', 'libvpx-vp9', '-pix_fmt', 'yuv420p'] + OPUS, '160x96', 'VP9', 'Opus'),
    'vp8.webm': (['-c:v', 'libvpx', '-pix_fmt', 'yuv420p', '-c:a', 'vorbis', '-strict', 'experimental'], '160x96', 'VP8', 'Vorbis'),
    'mpeg4.avi': (['-c:v', 'mpeg4'] + MP3, '160x96', 'MPEG-4', 'MP3'),
    'msmpeg4.avi': (['-c:v', 'msmpeg4'] + NONE, '160x96', 'MSMPEG4V3', None),
    'mpeg4.divx': (['-c:v', 'mpeg4', '-vtag', 'DX50', '-f', 'avi'] + NONE, '160x96', 'MPEG-4', None),
    'mpeg4.xvid': (['-c:v', 'mpeg4', '-vtag', 'XVID', '-f', 'avi'] + NONE, '160x96', 'MPEG-4', None),
    'sorenson.flv': (['-c:v', 'flv'] + MP3, '160x96', 'FLV1', 'MP3'),
    'h264.flv': (H264 + AAC, '160x96', 'H.264', 'AAC'),
    'screen.flv': (['-c:v', 'flashsv'] + NONE, '160x96', 'FLASHSV', None),
    'h264.f4v': (H264 + AAC, '160x96', 'H.264', 'AAC'),
    'wmv2.wmv': (['-c:v', 'wmv2', '-c:a', 'wmav2', '-b:a', '32k'], '160x96', 'WMV2', 'WMAV2'),
    'wmv1.asf': (['-c:v', 'wmv1', '-c:a', 'wmav1', '-b:a', '32k'], '160x96', 'WMV1', 'WMAV1'),
    'rv10.rm': (['-s', '176x144', '-c:v', 'rv10'] + NONE, '176x144', 'RV10', None),
    'rv20.rmvb': (['-s', '176x144', '-c:v', 'rv20', '-f', 'rm', '-c:a', 'ac3', '-b:a', '64k'], '176x144', 'RV20', 'AC-3'),
    'theora.ogv': (['-c:v', 'libtheora', '-pix_fmt', 'yuv420p'] + NONE, '160x96', 'THEORA', None),
    'mpeg2.mxf': (MPEG2 + NONE, '160x96', 'MPEG-2', None),
    'mpeg2.wtv': (MPEG2 + ['-t', '0.7', '-c:a', 'mp2', '-b:a', '64k'], '160x96', 'MPEG-2', 'MP2'),
    'raw.mjpeg': (['-c:v', 'mjpeg', '-pix_fmt', 'yuvj420p', '-f', 'mjpeg'] + NONE, '160x96', 'MJPEG', None),
    'raw.hevc': (H265 + ['-f', 'hevc'] + NONE, '160x96', 'H.265', None),
    'h264.mp4': (H264 + AAC, '160x96', 'H.264', 'AAC'),
    'h264.mov': (H264 + AAC, '160x96', 'H.264', 'AAC'),
    'h264.ts': (H264 + AAC, '160x96', 'H.264', 'AAC'),
    'mpeg2.mpg': (MPEG2 + NONE, '160x96', 'MPEG-2', None),
    'mpeg4.3gp': (['-c:v', 'mpeg4'] + NONE, '160x96', 'MPEG-4', None),
}


def make_samples(ffmpeg):
    quarter = ';'.join(f'color={color}:s=80x48:r=10:d=0.8[{name}]' for name, color in zip('abcd', ('red', 'lime', 'blue', 'white')))
    picture = f'{quarter};color=black:s=160x96:r=10:d=0.4[k];[a][b]hstack[t];[c][d]hstack[u];[t][u]vstack[q];[k][q]concat=n=2[out0]'
    videos.mkdir(parents=True, exist_ok=True)
    for name, (options, size, _, _) in samples.items():
        target = videos / name
        if target.exists():
            continue
        sound = [] if '-an' in options else ['-f', 'lavfi', '-i', 'sine=440:r=48000:d=1.2,aformat=channel_layouts=stereo']
        scale = ['-s', size] if '-s' not in options else []
        run = subprocess.run([ffmpeg, '-v', 'error', '-nostdin', '-f', 'lavfi', '-i', picture, *sound, *scale, *options,
                              '-metadata', 'creation_time=2024-05-06T07:08:09Z', '-fflags', '+bitexact', '-flags:v', '+bitexact',
                              '-flags:a', '+bitexact', str(target)], capture_output=True, text=True)
        if run.returncode:
            target.unlink(missing_ok=True)
        print(name, f'{target.stat().st_size} bytes' if target.exists() else f'not made: {run.stderr.strip()[-200:]}')


def finder(app):
    register = '/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'
    if plistlib.loads((app / 'Contents/Info.plist').read_bytes())['CFBundleIdentifier'] != 'com.roccobot.nami.debug':
        sys.exit('--finder registers the app and then forgets it: only for the Debug app.')
    with tempfile.TemporaryDirectory(prefix='nami-finder-') as directory:
        directory = Path(directory).resolve()
        # New files, so that no thumbnail is already in the cache of macOS
        (directory / 'videos').mkdir()
        for name in ('h264.mp4', 'h264.mov', 'h264.mkv', 'av1.mkv', 'vp9.webm', 'sorenson.flv', 'wmv2.wmv'):
            shutil.copyfile(videos / name, directory / 'videos' / name)
        program = directory / 'finder-video-checks'
        subprocess.run(['xcrun', 'swiftc', '-module-cache-path', str(directory / 'ModuleCache'), str(root / 'Tests/FinderVideoChecks.swift'), '-o', str(program)], check=True)
        subprocess.run([register, '-f', app], check=True)
        try:
            for extension in (app / 'Contents/PlugIns').glob('*.appex'):
                subprocess.run(['pluginkit', '-a', extension], check=True)
            time.sleep(2)  # the extensions are found a moment later
            code = subprocess.run([program, app, directory / 'videos']).returncode
        finally:
            subprocess.run([register, '-u', app], check=True)
    print('done: ' + ('something does not work' if code else 'everything works'))
    sys.exit(code)


def between(text, start, end):
    first = text.index(start)
    return text[first:text.index(end, first)]


options = argparse.ArgumentParser()
options.add_argument('--program', type=Path, default=vendor / 'nami-ffmpeg')
options.add_argument('--time', type=Path)
options.add_argument('--make-samples')
options.add_argument('--finder', type=Path)
options = options.parse_args()
if options.make_samples:
    make_samples(options.make_samples)
    sys.exit()

if options.finder:
    finder(options.finder.resolve())

source = root / 'FlowVision/Sources'
image = (source / 'Common/ImageProcess.swift').read_text()
panel = (source / 'Views/ScandaglioVideo.swift').read_text()
stubs = '''import AppKit
import AVFoundation
struct Settings { var doNotUseFFmpeg = false }
var globalVar = Settings()
enum TestLogLevel { case info, warn, error }
var logged: [String] = []
func log(_ items: Any..., level: TestLogLevel = .info) { logged.append(items.map { "\\($0)" }.joined(separator: " ")) }
enum ScandaglioReader {}
extension ScandaglioReader {
static func panelFacts(_ url: URL) -> ScandaglioVideoFacts? { ffprobeFacts(url: url) }
'''
main = (stubs + panel[panel.index('    // MARK: FFprobe'):] + between(panel, 'struct ScandaglioVideoFacts', '\nextension ScandaglioReader')
        + between(image, 'func getVideoThumbnailFFmpeg(', '\nfunc getFileTypeIcon(')
        + between(image, 'func getVideoMetadataFormatedFFmpeg(', '\nfunc getImageInfo(')
        + (root / 'Tests/VideoToolsChecks.swift').read_text())
failed = 0


def check(good, what, detail=''):
    global failed
    failed += not good
    print(f"{'ok  ' if good else 'FAIL'} {what}" + (f': {detail}' if detail and not good else ''))


program = options.program.resolve()
with tempfile.TemporaryDirectory(prefix='nami-video-tools-') as directory:
    directory = Path(directory).resolve()
    (directory / 'main.swift').write_text(main)
    executable = directory / 'video-tools-checks'
    subprocess.run(['xcrun', 'swiftc', '-O', '-target', 'arm64-apple-macos12.0', '-module-cache-path', str(directory / 'ModuleCache'),
                    str(source / 'Common/FFmpegKit.swift'),
                    str(source / 'Common/FFmpegProgram.swift'), str(root / 'QuickLookVideo/VideoFile.swift'), str(root / 'QuickLookVideo/VideoService.swift'),
                    str(source / 'Common/ImageFacts.swift'), str(directory / 'main.swift'), '-o', str(executable)], check=True)
    if options.time:
        sys.exit(subprocess.run([executable, 'time', program, options.time.resolve()]).returncode)
    # The program itself.
    if options.program == vendor / 'nami-ffmpeg':
        listed = (vendor / 'nami-ffmpeg.sha256').read_text().split()[0]
        check(hashlib.sha256(program.read_bytes()).hexdigest() == listed, 'the program is the one build-ffmpeg.sh made')
    archs = subprocess.run(['lipo', '-archs', program], capture_output=True, text=True).stdout.strip()
    check(archs == 'arm64', 'the program is for Apple silicon alone', archs)
    system = subprocess.run(['vtool', '-show-build', program], capture_output=True, text=True).stdout
    check('minos 12.0' in system, 'the program starts from macOS 12', system)
    libraries = [line.split()[0] for line in subprocess.run(['otool', '-L', program], capture_output=True, text=True).stdout.splitlines()[1:]]
    check(all(name.startswith(('/usr/lib/', '/System/Library/')) for name in libraries), 'the program needs macOS alone', str(libraries))
    missing = [name for name in samples if not (videos / name).is_file()]
    check(not missing, 'there is a sample for every format', ', '.join(missing))
    wanted = {name: {'size': size, 'video': video, 'sound': sound} for name, (_, size, video, sound) in samples.items() if name not in missing}
    (directory / 'wanted.json').write_text(json.dumps(wanted))
    (directory / 'work').mkdir()
    result = subprocess.run([executable, 'check', program, videos, directory / 'wanted.json', directory / 'work'])
    failed += result.returncode != 0
print('done: ' + ('everything works' if not failed else 'something does not work'))
sys.exit(bool(failed))
