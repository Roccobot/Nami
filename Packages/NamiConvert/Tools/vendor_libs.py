#!/usr/bin/env python3
"""Copies into Vendor/ only the sources of libwebp and libjxl that the package needs.

Usage: python3 -I Tools/vendor_libs.py <libwebp folder> <libjxl folder with its submodules> <Vendor>

Only .c, .cc and .h files are copied (plus the licenses), so SwiftPM builds exactly the
sources of the official libraries, with no unhandled files.
"""
import os
import re
import shutil
import sys

webp_src, jxl_src, vendor = (os.path.abspath(p) for p in sys.argv[1:4])


def copy(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copy2(src, dst)


def copy_tree(src_dir, dst_dir, exts, skip=lambda rel: False):
    for root, _, files in os.walk(src_dir):
        for f in files:
            if not f.endswith(exts):
                continue
            path = os.path.join(root, f)
            rel = os.path.relpath(path, src_dir)
            if skip(rel):
                continue
            copy(path, os.path.join(dst_dir, rel))


def is_test(rel):
    name = os.path.basename(rel)
    return bool(re.search(r"(_test|_gbench|_fuzzer|test_utils|_testonly|test_image)\.(cc|h)$", name)) or "/test" in "/" + rel


# ---------------------------------------------------------------- libwebp
w = os.path.join(vendor, "CWebP")
shutil.rmtree(w, ignore_errors=True)
for d in ["dec", "demux", "dsp", "enc", "mux", "utils", "webp"]:
    copy_tree(os.path.join(webp_src, "src", d), os.path.join(w, "src", d), (".c", ".h"))
copy_tree(os.path.join(webp_src, "sharpyuv"), os.path.join(w, "sharpyuv"), (".c", ".h"))
os.makedirs(os.path.join(w, "licenses"), exist_ok=True)
for f in ["COPYING", "PATENTS", "AUTHORS"]:
    copy(os.path.join(webp_src, f), os.path.join(w, "licenses", f))
# Public headers for Swift: only the C API for encoding, muxing and decoding.
inc = os.path.join(w, "include")
os.makedirs(inc, exist_ok=True)
with open(os.path.join(inc, "CWebP.h"), "w") as fh:
    fh.write('#include "../src/webp/types.h"\n#include "../src/webp/encode.h"\n#include "../src/webp/decode.h"\n'
             '#include "../src/webp/mux_types.h"\n#include "../src/webp/mux.h"\n#include "../src/webp/demux.h"\n')

# ---------------------------------------------------------------- libjxl
j = os.path.join(vendor, "CJXL")
shutil.rmtree(j, ignore_errors=True)
lists = open(os.path.join(jxl_src, "lib", "jxl_lists.cmake")).read()


def cmake_list(name):
    m = re.search(r"set\(" + name + r"\n(.*?)\)", lists, re.S)
    return [x.strip() for x in m.group(1).split() if x.strip()]


sources = []
for name in ["JPEGXL_INTERNAL_BASE_SOURCES", "JPEGXL_INTERNAL_CMS_SOURCES", "JPEGXL_INTERNAL_DEC_SOURCES",
             "JPEGXL_INTERNAL_DEC_BOX_SOURCES", "JPEGXL_INTERNAL_DEC_JPEG_SOURCES", "JPEGXL_INTERNAL_ENC_SOURCES",
             "JPEGXL_INTERNAL_THREADS_SOURCES"]:
    sources += cmake_list(name)
lib = os.path.join(jxl_src, "lib")
for rel in sorted(set(sources)):
    copy(os.path.join(lib, rel), os.path.join(j, "lib", rel))
# Every internal header (some are included without being in the lists).
copy_tree(os.path.join(lib, "jxl"), os.path.join(j, "lib", "jxl"), (".h",), skip=is_test)
copy_tree(os.path.join(lib, "threads"), os.path.join(j, "lib", "threads"), (".h",), skip=is_test)
# Public C headers (without the C++ variants *_cxx.h, which Swift does not import).
pub = os.path.join(j, "lib", "include", "jxl")
copy_tree(os.path.join(lib, "include", "jxl"), pub, (".h",), skip=lambda rel: rel.endswith("_cxx.h"))
ver = open(os.path.join(jxl_src, "lib", "CMakeLists.txt")).read()
major, minor, patch = (re.search(r"set\(JPEGXL_%s_VERSION (\d+)\)" % k, ver).group(1) for k in ["MAJOR", "MINOR", "PATCH"])
tmpl = open(os.path.join(lib, "jxl", "version.h.in")).read()
tmpl = tmpl.replace("@JPEGXL_MAJOR_VERSION@", major).replace("@JPEGXL_MINOR_VERSION@", minor).replace("@JPEGXL_PATCH_VERSION@", patch)
open(os.path.join(pub, "version.h"), "w").write(tmpl)
for base in ["JXL", "JXL_CMS", "JXL_THREADS"]:
    fname = base.lower() + "_export.h"
    open(os.path.join(pub, fname), "w").write(
        "/* Generated for a static build (what CMake's generate_export_header writes with *_STATIC_DEFINE). */\n"
        f"#ifndef {base}_EXPORT_H\n#define {base}_EXPORT_H\n"
        f"#define {base}_EXPORT\n#define {base}_NO_EXPORT\n"
        f"#define {base}_DEPRECATED __attribute__((__deprecated__))\n"
        f"#define {base}_DEPRECATED_EXPORT {base}_EXPORT {base}_DEPRECATED\n"
        f"#define {base}_DEPRECATED_NO_EXPORT {base}_NO_EXPORT {base}_DEPRECATED\n#endif\n")
with open(os.path.join(j, "lib", "include", "module.modulemap"), "w") as fh:
    fh.write('module CJXL {\n    header "jxl/encode.h"\n    header "jxl/decode.h"\n'
             '    header "jxl/thread_parallel_runner.h"\n    export *\n}\n')

tp = os.path.join(jxl_src, "third_party")
# Highway: the seven units of the library and every header.
hwy = os.path.join(tp, "highway")
for f in ["abort.cc", "aligned_allocator.cc", "nanobenchmark.cc", "per_target.cc", "print.cc", "targets.cc", "timer.cc"]:
    copy(os.path.join(hwy, "hwy", f), os.path.join(j, "third_party", "highway", "hwy", f))
copy_tree(os.path.join(hwy, "hwy"), os.path.join(j, "third_party", "highway", "hwy"), (".h",),
          skip=lambda rel: rel.startswith("contrib") or is_test(rel) or "tests/" in rel)
# Brotli: common, dec and enc, in C.
br = os.path.join(tp, "brotli", "c")
for d in ["common", "dec", "enc", "include"]:
    copy_tree(os.path.join(br, d), os.path.join(j, "third_party", "brotli", "c", d), (".c", ".h"))
# skcms: the baseline version only (arm64).
sk = os.path.join(tp, "skcms")
for f in ["skcms.cc", "skcms.h", "src/skcms_TransformBaseline.cc", "src/Transform_inl.h", "src/skcms_Transform.h",
          "src/skcms_internals.h", "src/skcms_public.h"]:
    copy(os.path.join(sk, f), os.path.join(j, "third_party", "skcms", f))
lic = os.path.join(j, "licenses")
os.makedirs(lic, exist_ok=True)
copy(os.path.join(jxl_src, "LICENSE"), os.path.join(lic, "libjxl-LICENSE"))
copy(os.path.join(jxl_src, "PATENTS"), os.path.join(lic, "libjxl-PATENTS"))
copy(os.path.join(jxl_src, "AUTHORS"), os.path.join(lic, "libjxl-AUTHORS"))
copy(os.path.join(hwy, "LICENSE"), os.path.join(lic, "highway-LICENSE"))
copy(os.path.join(tp, "brotli", "LICENSE"), os.path.join(lic, "brotli-LICENSE"))
copy(os.path.join(sk, "LICENSE"), os.path.join(lic, "skcms-LICENSE"))

# The repository of Nami accepts no em or en dash in any line it adds. The few that the libraries
# have are in comments, and become a hyphen: the code is the one of the official sources.
DASHES = (chr(0x2013), chr(0x2014))
for base in (w, j):
    for root, _, files in os.walk(base):
        for f in files:
            if not f.endswith((".c", ".cc", ".h")):
                continue
            path = os.path.join(root, f)
            text = open(path, encoding="utf-8", errors="surrogateescape").read()
            if any(d in text for d in DASHES):
                for d in DASHES:
                    text = text.replace(d, "-")
                open(path, "w", encoding="utf-8", errors="surrogateescape").write(text)
                print("dashes in comments made plain:", os.path.relpath(path, vendor))
print("libjxl", f"{major}.{minor}.{patch}", "sources:", len(set(sources)))
