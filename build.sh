#!/bin/sh
# build.sh <sysroot> [shtest]   builds build/libsuperdrastic.so (and with "shtest", build/shtest) for aarch64 Linux.
#
# <sysroot>: an aarch64 glibc >= 2.38 sysroot with libdrm's headers and libdrm.so. One way to make it (what CI does,
# see .github/workflows/build.yml): extract the Debian trixie arm64 packages libc6, libc6-dev, linux-libc-dev,
# libdrm-dev, libdrm2, libgcc-14-dev and libgcc-s1 into one directory, then `ln -s usr/lib <sysroot>/lib`.
# Needs clang, lld and llvm-strip on the build machine (any architecture).
set -e
SR=${1:?usage: build.sh <aarch64-sysroot> [shtest]}
cd "$(dirname "$0")"
mkdir -p build
RC=src/third_party/rcheevos
# src/rast: our 3D rasterizer for DraStic's hi-res mode (off unless DSFLIP_RAST=1; see src/rast/README.md)
# OCR lookup (Tier 1): Safir VOCR + dict core. Set SAFIR_DIR or place safir at ../safir.
SAFIR_DIR="${SAFIR_DIR:-$(cd "$PWD/../../OCR/safir" 2>/dev/null && pwd)}"
OCR_SRCS=""; OCR_INC=""; OCR_DEFS=""
if [ -d "$SAFIR_DIR/core" ]; then
    OCR_SRCS="src/ocr_lookup.c src/anki_net.c $SAFIR_DIR/core/safir_ledger.c $SAFIR_DIR/core/ocr/safir_ocr_vocr.c \
      $SAFIR_DIR/core/dict/safir_deinflect.c $SAFIR_DIR/core/dict/safir_dict.c $SAFIR_DIR/core/dict/safir_inflate.c $SAFIR_DIR/core/layout/safir_text.c $SAFIR_DIR/core/crop/safir_crop.c $SAFIR_DIR/core/crop/safir_jpeg_crop.c $SAFIR_DIR/core/crop/safir_prescan.c \
      $SAFIR_DIR/core/anki/safir_anki.c \
      $SAFIR_DIR/libs/vocr/vocr.c $SAFIR_DIR/libs/vocr/vocr_lines.c $SAFIR_DIR/libs/vocr/vocr_textspot6.c $SAFIR_DIR/libs/vocr/vocr_lines_rows.c \
      $SAFIR_DIR/libs/picojpeg/picojpeg.c"
    OCR_INC="-Isrc/third_party/safir_override -I$SAFIR_DIR/include -I$SAFIR_DIR/libs/vocr -I$SAFIR_DIR/libs/picojpeg -I$SAFIR_DIR/core/ocr"
    OCR_DEFS="-DDSFLIP_OCR=1"
    echo "OCR: enabled ($SAFIR_DIR)"
else
    echo "OCR: disabled (no safir at $SAFIR_DIR)"
fi
SRCS="src/dsflip.c src/shader.c src/audio.c src/ra.c src/ui.c src/volume.c src/cpugov.c src/resume.c src/menu.c src/lang.c src/lid.c $(ls $RC/src/rc_client.c $RC/src/rc_compat.c \
      $RC/src/rc_util.c $RC/src/rc_version.c $RC/src/rcheevos/*.c $RC/src/rapi/*.c $RC/src/rhash/*.c) \
      src/rast/rast.c src/rast/b0.c src/rast/fused.c src/rast/fused_neon.c src/rast/fused_asm.c src/rast/defer.c src/rast/hr.c src/rast/comp.c src/rast/rast_kern.S $(ls src/rast/spec/*.c) $OCR_SRCS"
python3 src/rast/kerngen.py src/rast/rast_kern.S
V=$(cat VERSION 2>/dev/null || echo dev)
CC="clang --target=aarch64-linux-gnu --sysroot=$SR -fuse-ld=lld -O2 -Wall -Wno-unused-function -ffp-contract=off"
$CC -shared -fPIC -DDSFLIP_VERSION="\"$V\"" -DRC_DISABLE_LUA -DRC_CLIENT_SUPPORTS_HASH -I"$SR/usr/include/libdrm" \
    -I$RC/include -I$RC/src -Isrc/third_party/stb $OCR_INC -o build/libsuperdrastic.so $SRCS -ldrm -lpthread -lm
llvm-strip --strip-unneeded build/libsuperdrastic.so
ls -l build/libsuperdrastic.so
if [ "$2" = shtest ]; then       # the shader benchmark (tools/shtest.c): runs a shader on a frame without DraStic
    $CC -I"$SR/usr/include/libdrm" -o build/shtest tools/shtest.c src/shader.c -ldrm -ldl
    ls -l build/shtest
fi
