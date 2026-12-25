#!/usr/bin/env python3
"""Copies into Vendor the encoders with more options: jpegli, libpng, libavif with libaom, libheif with x265.

Usage: python3 -I Tools/vendor_encoders.py <folder with the sources> Vendor --cmake <cmake>

The folder holds the official sources, one folder per library: jpegli, libpng, aom, libavif,
libheif, x265 (the tags are in CREDITS.md). CMake only configures them, in a build folder next to
the sources; from its list of files the script copies what those files need and nothing else:
encoders for Apple silicon, without decoders, tools or tests.
x265 is built twice, for 8 and 10 bits: the second target is made of files that include the first.
"""
import argparse
import json
import re
import shlex
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

COMMON = ["-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_ARCHITECTURES=arm64", "-DCMAKE_OSX_DEPLOYMENT_TARGET=12.0",
          "-DCMAKE_EXPORT_COMPILE_COMMANDS=1", "-DBUILD_SHARED_LIBS=OFF"]
AOM = ["-DENABLE_TESTS=0", "-DENABLE_EXAMPLES=0", "-DENABLE_TOOLS=0", "-DENABLE_DOCS=0", "-DCONFIG_AV1_DECODER=0",
       "-DCONFIG_LIBYUV=0", "-DCONFIG_WEBM_IO=0", "-DCONFIG_RUNTIME_CPU_DETECT=0", "-DENABLE_SVE=0", "-DENABLE_SVE2=0",
       "-DENABLE_NEON_I8MM=0"]
# The rest of libaom is for its tools.
AOM_PARTS = ("aom", "aom_dsp", "aom_mem", "aom_ports", "aom_scale", "aom_util", "av1", "third_party")
AVIF = ["-DAVIF_LIBYUV=OFF", "-DAVIF_LIBSHARPYUV=OFF"]
HEIF_OFF = ["LIBDE265", "AOM_ENCODER", "AOM_DECODER", "DAV1D", "X264", "OpenH264_DECODER", "LIBSHARPYUV", "EXAMPLES",
            "GDK_PIXBUF", "UNCOMPRESSED_CODEC", "HEADER_COMPRESSION", "OpenJPEG_ENCODER", "OpenJPEG_DECODER",
            "OPENJPH_ENCODER", "JPEG_ENCODER", "JPEG_DECODER", "FFMPEG_DECODER", "KVAZAAR", "UVG266", "VVENC", "VVDEC",
            "SvtEnc", "RAV1E"]
X265 = ["-DENABLE_SHARED=OFF", "-DENABLE_CLI=OFF", "-DENABLE_SVE=OFF", "-DENABLE_SVE2=OFF", "-DENABLE_SVE2_BITPERM=OFF",
        "-DCMAKE_POLICY_VERSION_MINIMUM=3.5"]
X265_ASM = ["asm", "mc-a", "mc-a-common", "sad-a", "pixel-util", "pixel-util-common", "p2s", "p2s-common", "blockcopy8",
            "ssd-a", "ssd-a-common", "intrapred", "dct", "sad-neon-dotprod", "ssd-neon-dotprod"]
# The dashes of typography are not allowed in the repository: they only appear in comments.
DASHES = str.maketrans({"\u2013": "-", "\u2014": "-"})


def configure(cmake, source, build, options):
    shutil.rmtree(build, ignore_errors=True)
    build.mkdir(parents=True)
    run = subprocess.run([cmake, str(source), *COMMON, *options], cwd=build, capture_output=True, text=True)
    if run.returncode:
        raise SystemExit(f"{source.name}: cmake does not configure\n{run.stdout[-1500:]}\n{run.stderr[-3000:]}")
    return json.loads((build / "compile_commands.json").read_text())


def needed(command):
    """The files a source needs, from the compiler itself."""
    words = shlex.split(command["command"])
    out = []
    skip = False
    for w in words:
        if skip:
            skip = False
        elif w in ("-o", "-MF", "-MT", "-MQ"):
            skip = True
        elif w not in ("-c", "-MD", "-MMD"):
            out.append(w)
    text = subprocess.run([*out, "-MM"], cwd=command["directory"], capture_output=True, text=True, check=True).stdout
    names = shlex.split(text.replace("\\\n", " ").split(":", 1)[1])
    return [(Path(command["directory"]) / n).resolve() for n in names]


def copy(path, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    data = path.read_bytes()
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        text = data.decode("latin-1")
    target.write_text(re.sub(r"[ \t]+$", "", text.translate(DASHES), flags=re.M), encoding="utf-8")


def collect(commands, roots, vendor, keep=lambda p: True):
    """Copies the sources of `commands` and their headers; `roots` maps a folder to where it goes in `vendor`."""
    with ThreadPoolExecutor() as pool:
        files = set().union(*pool.map(needed, [c for c in commands if keep(Path(c["file"]))]))
    for f in sorted(f for f in files if ".sdk" not in str(f)):
        for root, place in roots:
            if f.is_relative_to(root):
                copy(f, vendor / place / f.relative_to(root))
                break
        else:
            raise SystemExit(f"unexpected file: {f}")


def fresh(folder):
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    return folder


def licenses(vendor, source, *names):
    for n in names:
        copy(source / n, vendor / "licenses" / Path(n).name)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("sources", type=Path)
    p.add_argument("vendor", type=Path)
    p.add_argument("--cmake", default="cmake")
    a = p.parse_args()
    src, vendor = a.sources.resolve(), a.vendor.resolve()
    builds = src / "build"

    # libaom: the encoder, for the instructions every Apple silicon Mac has.
    out, b = fresh(vendor / "CAOM"), builds / "aom"
    commands = configure(a.cmake, src / "aom", b, AOM)
    collect(commands, [(b, "."), (src / "aom", ".")], out,
            lambda f: f.is_relative_to(src / "aom") and f.relative_to(src / "aom").parts[0] in AOM_PARTS or f.parent == b / "config")
    # The one file of `common` that the encoder calls.
    copy(src / "aom/common/args_helper.c", out / "common/args_helper.c")
    for h in ("aom.h", "aom_codec.h", "aom_encoder.h", "aom_frame_buffer.h", "aom_image.h", "aom_integer.h", "aomcx.h",
              "aom_external_partition.h", "aom_ext_ratectrl.h", "aom_tpl.h"):
        copy(src / "aom/aom" / h, out / "include/aom" / h)
    licenses(out, src / "aom", "LICENSE", "PATENTS")

    # libavif: its aom codec file is not in the configuration, which would look for a built libaom.
    out, b = fresh(vendor / "CAVIF"), builds / "avif"
    commands = configure(a.cmake, src / "libavif", b, AVIF)
    collect(commands, [(src / "libavif", ".")], out, lambda f: not f.is_relative_to(b))
    copy(src / "libavif/src/codec_aom.c", out / "src/codec_aom.c")
    copy(src / "libavif/include/avif/avif.h", out / "include/avif/avif.h")
    licenses(out, src / "libavif", "LICENSE")

    # x265: 8 bits, and 10 bits through files that include those of the first target.
    out, b = fresh(vendor / "CX265"), builds / "x265"
    commands = configure(a.cmake, src / "x265/source", b, X265)
    collect(commands, [(b, "."), (src / "x265/source", ".")], out)
    for s in X265_ASM:
        copy(src / f"x265/source/common/aarch64/{s}.S", out / f"common/aarch64/{s}.S")
    for h in ("x265.h", "x265_config.h"):
        copy((b if h == "x265_config.h" else src / "x265/source") / h, out / "include" / h)
        (out / h).unlink(missing_ok=True)
    licenses(out, src / "x265", "COPYING")
    deep = fresh(vendor / "CX265Deep")
    for f in sorted([*out.rglob("*.cpp"), *out.rglob("*.S")]):
        r = f.relative_to(out)
        t = deep / r
        t.parent.mkdir(parents=True, exist_ok=True)
        t.write_text(f'// The same code as CX265, compiled for 10 bits.\n#include "{"../" * len(r.parts)}CX265/{r}"\n')
    (deep / "include").mkdir()
    (deep / "include/x265_deep.h").write_text("// Nothing to declare: x265 finds its 10-bit version by itself.\n")

    # libheif: only the writing of HEVC through x265.
    out, b = fresh(vendor / "CHEIF"), builds / "heif"
    stub = builds / "stub"
    fresh(stub)
    for h in ("x265.h", "x265_config.h"):
        shutil.copy(vendor / "CX265/include" / h, stub / h)
    (stub / "libx265.a").touch()
    commands = configure(a.cmake, src / "libheif", b, [
        "-DENABLE_PLUGIN_LOADING=OFF", "-DWITH_X265=ON", "-DBUILD_TESTING=OFF", "-DBUILD_DOCUMENTATION=OFF",
        f"-DX265_INCLUDE_DIR={stub}", f"-DX265_LIBRARY={stub}/libx265.a", *[f"-DWITH_{o}=OFF" for o in HEIF_OFF]])
    collect(commands, [(stub, "x265"), (b / "libheif", "libheif"), (b, "."), (src / "libheif", ".")], out)
    shutil.rmtree(out / "x265")
    for h in sorted((src / "libheif/libheif/api/libheif").glob("heif*.h")):
        copy(h, out / "include/libheif" / h.name)
    copy(b / "libheif/heif_version.h", out / "include/libheif/heif_version.h") if (b / "libheif/heif_version.h").exists() else None
    licenses(out, src / "libheif", "COPYING")

    # jpegli: Highway is the copy that CJXL already holds.
    out, j = fresh(vendor / "CJPEGLI"), src / "jpegli"
    listing = re.search(r"set\(JPEGLI_INTERNAL_JPEGLI_SOURCES(.*?)\)", (j / "lib/jpegli_lists.cmake").read_text(), re.S).group(1).split()
    for f in listing:
        copy(j / "lib" / f, out / "lib" / f)
    for h in (j / "lib/base").glob("*.h"):
        copy(h, out / "lib/base" / h.name)
    turbo = j / "third_party/libjpeg-turbo"
    config = (turbo / "jconfig.h.in").read_text()
    values = {"JPEG_LIB_VERSION": "62", "BITS_IN_JSAMPLE": "8"}
    config = re.sub(r"@(\w+)@", lambda m: values.get(m[1], ""), config)
    config = re.sub(r"#cmakedefine(?:01)? +(\w+)(.*)", lambda m: f"#define {m[1]}{m[2] or ' 1'}" if m[1] in ("MEM_SRCDST_SUPPORTED", "C_ARITH_CODING_SUPPORTED", "D_ARITH_CODING_SUPPORTED") or m[1] in values else f"/* #undef {m[1]} */", config)
    (out / "include").mkdir()
    (out / "include/jconfig.h").write_text(config.translate(DASHES))
    for h in ("jpeglib.h", "jmorecfg.h"):
        copy(turbo / h, out / "include" / h)
    licenses(out, j, "LICENSE", "PATENTS")
    copy(turbo / "LICENSE.md", out / "licenses/LICENSE-libjpeg-turbo.md")
    copy(turbo / "README.ijg", out / "licenses/README.ijg")

    # libpng: the zlib is the one of macOS.
    out, g = fresh(vendor / "CPNG"), src / "libpng"
    for n in ("png", "pngerror", "pngget", "pngmem", "pngpread", "pngread", "pngrio", "pngrtran", "pngrutil", "pngset",
              "pngtrans", "pngwio", "pngwrite", "pngwtran", "pngwutil"):
        copy(g / f"{n}.c", out / f"{n}.c")
    for h in ("pngpriv.h", "pngstruct.h", "pnginfo.h", "pngdebug.h"):
        copy(g / h, out / h)
    for f in (g / "arm").glob("*"):
        if f.suffix in (".c", ".h"):
            copy(f, out / "arm" / f.name)
    for h in ("png.h", "pngconf.h"):
        copy(g / h, out / "include" / h)
    copy(g / "scripts/pnglibconf.h.prebuilt", out / "include/pnglibconf.h")
    licenses(out, g, "LICENSE")

    for d in ("CAOM", "CAVIF", "CX265", "CX265Deep", "CHEIF", "CJPEGLI", "CPNG"):
        files = [f for f in (vendor / d).rglob("*") if f.is_file()]
        print(f"{d}: {len(files)} files, {sum(f.stat().st_size for f in files) / 1e6:.1f} MB")


main()
