#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$SCRIPT_DIR"

DEVICE="harpia"
VERSION="1.0"
API=24
NDK_VERSION="r30"
NDK_URL="https://dl.google.com/android/repository/android-ndk-r30-linux.zip"

WORKSPACE="$SCRIPT_DIR/workspace"
BUILD_DIR="$SCRIPT_DIR/build"
TEMP_DIR="$SCRIPT_DIR/temp"

echo "[chessdr0id] Preparing build for ${DEVICE}..."

if [[ "$(uname -m)" != "x86_64" ]]; then
    echo "Error: This build requires an x86_64 host." >&2
    exit 1
fi

for cmd in curl unzip zip; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: Missing dependency: $cmd" >&2
        exit 1
    fi
done

mkdir -p "$TEMP_DIR" "$BUILD_DIR"

echo "[1/6] Downloading ChessMngr..."

curl -fL \
    "https://raw.githubusercontent.com/chessdr0id/chessutils/refs/heads/main/bin/chessmngr.c" \
    -o "$TEMP_DIR/chessmngr.c"

echo "[2/6] Preparing Android NDK..."

NDK="$TEMP_DIR/android-ndk-${NDK_VERSION}"
CLANG="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/clang"

if [[ ! -x "$CLANG" ]]; then
    curl -fL "$NDK_URL" -o "$TEMP_DIR/ndk-${NDK_VERSION}.zip"
    unzip -q -o "$TEMP_DIR/ndk-${NDK_VERSION}.zip" -d "$TEMP_DIR"
fi

if [[ ! -x "$CLANG" ]]; then
    echo "Error: NDK Clang not found." >&2
    exit 1
fi

echo "[3/6] Compiling ChessMngr..."

"$CLANG" \
    --target="armv7a-linux-androideabi${API}" \
    -march=armv7-a \
    -mfloat-abi=softfp \
    -mfpu=vfpv3-d16 \
    -fPIE \
    -pie \
    -Wall \
    -Wextra \
    -O2 \
    "$TEMP_DIR/chessmngr.c" \
    -o "$TEMP_DIR/chessmngr"

echo "[4/6] Preparing module structure..."

rm -rf "$WORKSPACE"
mkdir -p "$WORKSPACE/system/bin"

cp "$TEMP_DIR/chessmngr" "$WORKSPACE/system/bin/chessmngr"

cat <<INFO > "$WORKSPACE/info.env"
CHESSDROID_VERSION=${VERSION}
CHESSDROID_DEVICE=${DEVICE}
INFO

cat <<'CUSTOMIZE' > "$WORKSPACE/customize.sh"
#!/system/bin/sh

SDK="$(getprop ro.build.version.sdk)"

if [ "$SDK" = "24" ] || [ "$SDK" = "25" ]; then
    :
else
    echo "customize.sh: Unsupported Android SDK: $SDK"
    exit 1
fi
CUSTOMIZE

echo "[5/6] Generating module scripts..."

BUILD_DATE="$(date +%Y%m%d)"
NIGHTLY_VERSION="chess1.0-${BUILD_DATE}-NIGHTLY-${DEVICE}"

cat <<POSTFS > "$WORKSPACE/post-fs-data.sh"
#!/system/bin/sh

MODDIR="\${0%/*}"

mkdir -p /data/chessdr0id
cp "\$MODDIR/info.env" /data/chessdr0id/info.env
chmod 0644 /data/chessdr0id/info.env

resetprop ro.cm.version "${NIGHTLY_VERSION}"
resetprop ro.chessdr0id.version 1.0
resetprop ro.chessdr0id.type nightly
POSTFS

cat <<INFO > "$WORKSPACE/module.prop"
id=chessdr0id
name=chessdr0id
version=${VERSION}
versionCode=1
author=chessdr0id
description=ChessDroid module for ${DEVICE}
INFO

chmod 0755 \
    "$WORKSPACE/system/bin/chessmngr" \
    "$WORKSPACE/customize.sh" \
    "$WORKSPACE/post-fs-data.sh"

chmod 0644 \
    "$WORKSPACE/info.env" \
    "$WORKSPACE/module.prop"

echo "[6/6] Packaging module..."

OUTPUT="$BUILD_DIR/chessdr0id-${DEVICE}-${VERSION}.zip"

(
    cd "$WORKSPACE"
    zip -qr "$OUTPUT" .
)

echo
echo "======================================"
echo " chessdr0id build completed!"
echo " Device: ${DEVICE}"
echo " Version: ${VERSION}"
echo " Nightly: ${NIGHTLY_VERSION}"
echo " Architecture: ARMv7"
echo " Minimum API: ${API}"
echo "======================================"
echo "Output: ${OUTPUT}"
