#!/bin/sh
# Builds Vendor/ffmpeg/nami-ffmpeg, the FFmpeg program Nami launches for the videos macOS cannot
# open. The sources are the official releases, checked against the SHA-256 written below; only the
# parts listed below are compiled, for Apple silicon and macOS 12.
#   scripts/build-ffmpeg.sh        downloads what is missing, builds, updates Vendor/ffmpeg
#   scripts/build-ffmpeg.sh -n     the same, but leaves the program in build/ffmpeg/out
# To update FFmpeg or dav1d change version and SHA-256, run it again, then run
# Tests/run_video_tools_checks.py. It needs Xcode and nothing else: meson and ninja, for dav1d, are
# installed in a Python environment inside build/ffmpeg, where everything temporary goes.
# On Roccobot's Mac run it under the build lock of the hub: buildlock.sh scripts/build-ffmpeg.sh
set -eu
cd "$(dirname "$0")/.."
ROOT=$PWD

FFMPEG=9.1
FFMPEG_SHA=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
DAV1D=1.6.0
DAV1D_SHA=bf6e056c1260cd0de03bacc41a49c738809750c7c3544ec2629070dc512562b7
# meson and ninja, with the SHA-256 of the packages of PyPI. From 1.12 meson asks for Python 3.10,
# and the one of Xcode is 3.9.
TOOLS='meson==1.11.2 --hash=sha256:7e4f6e83fec83e3eaac928e058b073c7557b282c35b6a2024cea143a39926a39
ninja==1.13.2 --hash=sha256:fd82e26c0706ad4ab88e5fdd26f3fab0a987a90f810160f6c322e752c6af298b'

# What Nami reads. FFmpeg tells a format from the content of a file and not from its name, so
# whatever is listed here can be reached by any file called .mkv: the list stays closed.
DEMUXERS=matroska,avi,flv,asf,rm,mxf,ogg,wtv,mov,mpegts,mpegps,mpegvideo,m4v,h264,hevc,mjpeg
VIDEO=h264,hevc,libdav1d,vp8,vp9,mpeg1video,mpeg2video,mpeg4,h263,h263i,h263p,flv,msmpeg4v1,msmpeg4v2,msmpeg4v3
VIDEO=$VIDEO,wmv1,wmv2,wmv3,vc1,mss2,vp3,theora,vp6,vp6a,vp6f,rv10,rv20,rv30,rv40,svq1,svq3,cinepak,indeo3,indeo4,indeo5
VIDEO=$VIDEO,mjpeg,mjpegb,dvvideo,dnxhd,prores,jpeg2000,ffv1,huffyuv,ffvhuff,utvideo,rawvideo,v210
VIDEO=$VIDEO,msvideo1,msrle,qtrle,rpza,flashsv,flashsv2,tscc,tscc2,zmbv,fraps,png
PARSERS=aac,aac_latm,ac3,av1,cook,dca,dnxhd,flac,h263,h264,hevc,jpeg2000,mjpeg,mlp,mpeg4video,mpegaudio,mpegvideo
PARSERS=$PARSERS,opus,png,prores,rv34,vc1,vorbis,vp3,vp8,vp9
# Sound: the first line lets ffprobe tell the channels and the frequency where the file does not
# say; the others are what QuickTime cannot play, converted to AAC for the Finder preview.
AUDIO=aac,aac_latm,ac3,eac3,mp3,amrnb,amrwb,cook
AUDIO=$AUDIO,vorbis,opus,flac,mp2,dca,mlp,truehd,wmav1,wmav2,wmapro,speex,nellymoser,adpcm_swf,adpcm_ms,adpcm_ima_wav
AUDIO=$AUDIO,pcm_s16le,pcm_s16be,pcm_s24le,pcm_u8,pcm_alaw,pcm_mulaw

export MACOSX_DEPLOYMENT_TARGET=12.0 LC_ALL=C
# Only the tools of macOS and Xcode: a library of Homebrew must not end up in the program.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
JOBS=${JOBS:-5}
WORK=$ROOT/build/ffmpeg
mkdir -p "$WORK/downloads" "$WORK/src" "$WORK/out"

fetch() { # address, SHA-256
  FILE=$WORK/downloads/${1##*/}
  [ -f "$FILE" ] || { curl -fsSL -o "$FILE.part" "$1" && mv "$FILE.part" "$FILE"; }
  if [ "$(shasum -a 256 "$FILE" | cut -d ' ' -f 1)" != "$2" ]; then
    echo "$FILE: its SHA-256 is not the one written in the script" >&2; exit 1
  fi
}
fetch "https://ffmpeg.org/releases/ffmpeg-$FFMPEG.tar.xz" "$FFMPEG_SHA"
fetch "https://downloads.videolan.org/pub/videolan/dav1d/$DAV1D/dav1d-$DAV1D.tar.xz" "$DAV1D_SHA"
for SOURCE in "ffmpeg-$FFMPEG" "dav1d-$DAV1D"; do
  rm -rf "$WORK/src/$SOURCE"
  tar -xf "$WORK/downloads/$SOURCE.tar.xz" -C "$WORK/src"
done

# dav1d, the AV1 decoder, as a static library.
if [ ! -x "$WORK/venv/bin/meson" ] || [ ! -x "$WORK/venv/bin/ninja" ]; then
  python3 -m venv "$WORK/venv"
  printf '%s\n' "$TOOLS" > "$WORK/tools.txt"
  "$WORK/venv/bin/pip" --disable-pip-version-check -q install --require-hashes --only-binary :all: -r "$WORK/tools.txt"
fi
rm -rf "$WORK/dav1d" "$WORK/dav1d-build"
(
  cd "$WORK/src/dav1d-$DAV1D"
  export PATH="$WORK/venv/bin:$PATH"
  meson setup "$WORK/dav1d-build" --prefix="$WORK/dav1d" --libdir=lib --buildtype=release \
    --default-library=static -Denable_tools=false -Denable_tests=false -Dlogging=false > "$WORK/dav1d.log"
  ninja -j "$JOBS" -C "$WORK/dav1d-build" install >> "$WORK/dav1d.log"
)

# FFmpeg asks pkg-config for dav1d: this answers for that library alone.
cat > "$WORK/pkg-config" <<EOF
#!/bin/sh
case "\$*" in
  *--version*) echo 0.29 ;;
  *dav1d*--cflags*|*--cflags*dav1d*) echo "-I$WORK/dav1d/include" ;;
  *dav1d*--libs*|*--libs*dav1d*) echo "-L$WORK/dav1d/lib -ldav1d" ;;
  *--exists*dav1d*) exit 0 ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$WORK/pkg-config"

# FFmpeg is built outside its sources: a relative path keeps the folders of this Mac out of the program.
rm -rf "$WORK/ffmpeg-build"
mkdir "$WORK/ffmpeg-build"
cd "$WORK/ffmpeg-build"
"../src/ffmpeg-$FFMPEG/configure" --prefix=/usr/local --pkg-config=../pkg-config --arch=arm64 --cc=clang \
  --disable-everything --disable-autodetect --disable-network --enable-small --enable-gpl \
  --disable-doc --disable-debug --disable-ffplay --disable-avdevice --enable-zlib --enable-libdav1d \
  --enable-videotoolbox --enable-demuxer="$DEMUXERS" --enable-decoder="$VIDEO,$AUDIO" --enable-parser="$PARSERS" \
  --enable-bsf=extract_extradata --enable-filter=scale,blackframe,metadata,select,aresample \
  --enable-encoder=mjpeg,h264_videotoolbox,aac --enable-muxer=image2pipe,mp4 --enable-protocol=fd,pipe \
  > ../ffmpeg-configure.log

# ffmpeg and ffprobe become two functions of one program: each keeps its names to itself (nmedit),
# apart from its entry point, and Vendor/ffmpeg/nami-ffmpeg.c calls one or the other.
for TOOL in ffmpeg ffprobe; do
  sed -i '' "s/^int main(/int ${TOOL}_main(int, char **); int ${TOOL}_main(/" "../src/ffmpeg-$FFMPEG/fftools/$TOOL.c"
  echo "_${TOOL}_main" > "$TOOL.names"
done
cat > nami.mak <<'EOF'
include Makefile
nami-ffmpeg: $(NAMI) ffmpeg.one.o ffprobe.one.o $(FF_DEP_LIBS)
	$(CC) -Os -Wall -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) $(LDFLAGS) -Wl,-dead_strip -o $@ $(NAMI) ffmpeg.one.o ffprobe.one.o $(FF_EXTRALIBS)
	$(STRIP) $@
ffmpeg.one.o: $(OBJS-ffmpeg)
ffprobe.one.o: $(OBJS-ffprobe)
%.one.o:
	ld -r -arch arm64 -o $*.all.o $^
	nmedit -s $*.names -o $@ $*.all.o
EOF
make -j "$JOBS" -f nami.mak NAMI="$ROOT/Vendor/ffmpeg/nami-ffmpeg.c" nami-ffmpeg > ../ffmpeg.log 2>&1 || { tail -30 ../ffmpeg.log >&2; exit 1; }

# Nothing of this Mac may be left in the program.
if strings -a nami-ffmpeg | grep -F "$HOME"; then echo "The program names folders of this Mac" >&2; exit 1; fi
if otool -L nami-ffmpeg | tail -n +2 | grep -vE '^\s(/usr/lib/|/System/Library/)'; then
  echo "The program needs a library macOS does not have" >&2; exit 1
fi
cp nami-ffmpeg "$WORK/out/nami-ffmpeg"
ls -l "$WORK/out/nami-ffmpeg"
[ "${1:-}" = -n ] && exit 0

VENDOR=$ROOT/Vendor/ffmpeg
cp "$WORK/out/nami-ffmpeg" "$VENDOR/nami-ffmpeg"
mkdir -p "$VENDOR/licenses"
cp "../src/ffmpeg-$FFMPEG/COPYING.GPLv2" "$VENDOR/licenses/FFmpeg-COPYING.GPLv2"
cp "../src/dav1d-$DAV1D/COPYING" "$VENDOR/licenses/dav1d-COPYING"
(cd "$VENDOR" && shasum -a 256 nami-ffmpeg | tee nami-ffmpeg.sha256)
