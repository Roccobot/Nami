# nami-ffmpeg

The program Nami launches to read the videos macOS cannot open: thumbnails, sizes and codecs in the app, previews and thumbnails in the Finder. It is FFmpeg's `ffmpeg` and `ffprobe` in one file, for Apple Silicon and macOS 12 or later, with only the parts Nami uses.

| | Version | License | Source | SHA-256 of the source |
|---|---|---|---|---|
| FFmpeg | 9.1 | GPL-2.0 or later | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz | `1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433` |
| dav1d | 1.6.0 | BSD-2-Clause | https://downloads.videolan.org/pub/videolan/dav1d/1.6.0/dav1d-1.6.0.tar.xz | `bf6e056c1260cd0de03bacc41a49c738809750c7c3544ec2629070dc512562b7` |

The texts of the licenses are in `licenses`; the checksum of the program is in `nami-ffmpeg.sha256`. The sources are not modified, except for the names of the two `main` functions, which `nami-ffmpeg.c` calls.

## Rebuild

`scripts/build-ffmpeg.sh` downloads the sources, checks them, builds them in `build/ffmpeg` and updates this folder; it needs only Xcode. The same Xcode gives the same file. To update a version, change its number and SHA-256 in the script and here, then run `Tests/run_video_tools_checks.py`.
