#!/usr/bin/env bash

CHESS_ROOT="${CHESS_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
CHESS_NDK_VERSION="${CHESS_NDK_VERSION:-r30}"
CHESS_NDK_URL="${CHESS_NDK_URL:-https://dl.google.com/android/repository/android-ndk-${CHESS_NDK_VERSION}-linux.zip}"
CHESS_SOURCE_URL="${CHESS_SOURCE_URL:-https://raw.githubusercontent.com/chessdr0id/chessutils/refs/heads/main/bin/chessmngr.c}"
CHESS_SOURCE_VENDORED="$CHESS_ROOT/common/src/chessmngr.c"
CHESS_FDROID_URL="${CHESS_FDROID_URL:-https://f-droid.org/F-Droid.apk}"
CHESS_FDROID_PRIV_OTA_URL="${CHESS_FDROID_PRIV_OTA_URL:-https://f-droid.org/repo/org.fdroid.fdroid.privileged.ota_2130.zip}"
CHESS_FDROID="${CHESS_FDROID:-1}"
CHESS_GOOGLE_SANS="${CHESS_GOOGLE_SANS:-1}"

chess_log() {
    printf '[chessdr0id] %s\n' "$*"
}

chess_warn() {
    printf '[chessdr0id] warning: %s\n' "$*" >&2
}

chess_die() {
    printf '[chessdr0id] error: %s\n' "$*" >&2
    exit 1
}

chess_require() {
    command -v "$1" >/dev/null 2>&1 || chess_die "missing dependency: $1"
}

chess_pkg_name() {
    local base
    base="$(basename "$1")"
    base="${base%.apk}"
    base="${base%.APK}"
    printf '%s' "$base" | tr -c 'A-Za-z0-9._-' '_'
}

chess_init() {
    : "${DEVICE:?DEVICE is not set}"
    : "${DEVICE_NAME:=$DEVICE}"
    : "${MODELS:=$DEVICE}"
    : "${ARCH:?ARCH is not set}"
    : "${API:?API is not set}"
    : "${SCREEN_WIDTH:=720}"
    : "${SCREEN_HEIGHT:=1280}"
    : "${SCREEN_FPS:=30}"
    : "${FRAME_FORMAT:=png}"
    : "${VERSION:=1.0}"
    : "${VERSION_CODE:=1}"
    : "${MIN_SDK:=$API}"
    : "${MAX_SDK:=$API}"
    : "${CODENAME:=}"

    case "${VERSION%%.*}" in
        ''|*[!0-9]*) chess_die "invalid VERSION: $VERSION" ;;
    esac
    [ "$MIN_SDK" -le "$MAX_SDK" ] || chess_die "MIN_SDK ($MIN_SDK) is greater than MAX_SDK ($MAX_SDK)"
    if [ "$API" -lt "$MIN_SDK" ] || [ "$API" -gt "$MAX_SDK" ]; then
        chess_die "API ($API) is outside the supported SDK range ($MIN_SDK-$MAX_SDK)"
    fi
    if [ "${VERSION%%.*}" -ge 2 ]; then
        [ "$MIN_SDK" -ge 26 ] || chess_die "VERSION $VERSION requires MIN_SDK >= 26"
        [ "$MAX_SDK" -le 27 ] || chess_die "VERSION $VERSION requires MAX_SDK <= 27"
    fi

    CHESS_BUILD_DIR="$CHESS_ROOT/build"
    CHESS_TEMP_DIR="$CHESS_ROOT/temp"
    CHESS_WORKSPACE="$CHESS_TEMP_DIR/workspace-$DEVICE"
    CHESS_BUILD_DATE="$(date +%Y%m%d)"
    CHESS_BASENAME="chessdr0id-$VERSION-$CHESS_BUILD_DATE-$DEVICE"
    CHESS_OUTPUT="$CHESS_BUILD_DIR/$CHESS_BASENAME.zip"
    CHESS_UNINSTALL="$CHESS_BUILD_DIR/$CHESS_BASENAME-uninstall.zip"
    CHESS_BOOTANIM_COPY="$CHESS_BUILD_DIR/$CHESS_BASENAME-bootanimation.zip"
    CHESS_BOOTANIM_PREVIEW="$CHESS_BUILD_DIR/$CHESS_BASENAME-bootanimation-preview.gif"
    CHESS_MANIFEST="$CHESS_BUILD_DIR/$CHESS_BASENAME.json"
    CHESS_BUILD_ID="chess$VERSION-$CHESS_BUILD_DATE-NIGHTLY-$DEVICE"
}

chess_parse_flags() {
    CHESS_NO_BOOTANIM="${CHESS_NO_BOOTANIM:-0}"
    CHESS_NO_UNINSTALL="${CHESS_NO_UNINSTALL:-0}"
    CHESS_BOOTANIM_ONLY="${CHESS_BOOTANIM_ONLY:-0}"
    CHESS_OFFLINE="${CHESS_OFFLINE:-0}"
    CHESS_FDROID="${CHESS_FDROID:-1}"
    CHESS_DEBUG_TOOLS="${CHESS_DEBUG_TOOLS:-1}"
    CHESS_GOOGLE_SANS="${CHESS_GOOGLE_SANS:-1}"
    CHESS_THEME="${CHESS_THEME:-0}"
    CHESS_KEYSTORE_PASS="${CHESS_KEYSTORE_PASS:-chessdr0id}"
    CHESS_KEY_ALIAS="${CHESS_KEY_ALIAS:-chessdr0id}"
    CHESS_EXTRA_APPS=()
    CHESS_OVERLAYS=()

    while (($#)); do
        case "$1" in
            --no-bootanim)
                CHESS_NO_BOOTANIM=1
                ;;
            --no-uninstall)
                CHESS_NO_UNINSTALL=1
                ;;
            --bootanim-only)
                CHESS_BOOTANIM_ONLY=1
                ;;
            --offline)
                CHESS_OFFLINE=1
                ;;
            --no-fdroid)
                CHESS_FDROID=0
                ;;
            --with-fdroid)
                CHESS_FDROID=1
                ;;
            --app)
                [ $# -ge 2 ] || chess_die "--app requires an APK path"
                CHESS_EXTRA_APPS+=("$2")
                shift
                ;;
            --overlay)
                [ $# -ge 2 ] || chess_die "--overlay requires an APK path"
                CHESS_OVERLAYS+=("$2")
                shift
                ;;
            --no-debug-tools)
                CHESS_DEBUG_TOOLS=0
                ;;
            --google-sans)
                CHESS_GOOGLE_SANS=1
                ;;
            --no-google-sans)
                CHESS_GOOGLE_SANS=0
                ;;
            --build-overlays|--theme)
                CHESS_THEME=1
                ;;
            --no-theme)
                CHESS_THEME=0
                ;;
            -h|--help)
                printf 'Usage: bash %s/chess.sh [options]\n' "$DEVICE"
                printf '  --no-bootanim    Skip bootanimation generation\n'
                printf '  --no-uninstall   Skip uninstall package generation\n'
                printf '  --bootanim-only  Only regenerate the bootanimation\n'
                printf '  --offline        Do not fetch chessmngr.c from chessutils\n'
                printf '  --no-fdroid      Do not bundle the F-Droid APK\n'
                printf '  --with-fdroid    Bundle F-Droid (default)\n'
                printf '  --app <apk>      Bundle an extra APK into /system/app (repeatable)\n'
                printf '  --overlay <apk>  Bundle an RRO overlay into /system/overlay (repeatable)\n'
                printf '  --no-debug-tools Do not install chessdbg (ADB/Wi-Fi toggle)\n'
                printf '  --google-sans    Replace Roboto with Google Sans (default)\n'
                printf '  --no-google-sans Keep the stock Roboto fonts\n'
                printf '  --build-overlays Compile the clock/status bar overlays on the host\n'
                printf '  --no-theme       Do not build the theme overlays\n'
                exit 0
                ;;
            *)
                chess_die "unknown option: $1"
                ;;
        esac
        shift
    done
}

chess_download() {
    local url="$1"
    local out="$2"

    if command -v curl >/dev/null 2>&1; then
        curl -fL -sS --retry 3 --connect-timeout 20 -A 'chessdr0id-builder/1.0' "$url" -o "$out"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$out" "$url"
    else
        return 1
    fi
}

chess_ndk_clang() {
    local root="$1"
    local host

    for host in linux-x86_64 darwin-x86_64 linux-aarch64; do
        if [ -x "$root/toolchains/llvm/prebuilt/$host/bin/clang" ]; then
            printf '%s\n' "$root/toolchains/llvm/prebuilt/$host/bin/clang"
            return 0
        fi
    done

    return 1
}

chess_install_ndk() {
    local root="$CHESS_TEMP_DIR/android-ndk-$CHESS_NDK_VERSION"
    local clang
    local archive="$CHESS_TEMP_DIR/ndk-$CHESS_NDK_VERSION.zip"

    if clang="$(chess_ndk_clang "$root")"; then
        printf '%s\n' "$clang"
        return 0
    fi

    chess_require unzip
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        chess_die "curl or wget is required to download the Android NDK"
    fi

    mkdir -p "$CHESS_TEMP_DIR"
    chess_log "Downloading Android NDK $CHESS_NDK_VERSION (x86_64)..." >&2
    chess_download "$CHESS_NDK_URL" "$archive" || chess_die "failed to download Android NDK"

    chess_log "Extracting Android NDK..." >&2
    unzip -q -o "$archive" -d "$CHESS_TEMP_DIR" || chess_die "failed to extract Android NDK"
    rm -f "$archive"

    clang="$(chess_ndk_clang "$root")" || chess_die "Android NDK clang not found after extraction"
    printf '%s\n' "$clang"
}

chess_select_toolchain() {
    local host candidate clang

    host="${CHESS_HOST_ARCH:-$(uname -m)}"
    case "$host" in
        x86_64|amd64)
            host=x86_64
            ;;
        aarch64|arm64)
            host=aarch64
            ;;
    esac
    CHESS_HOST_ARCH="$host"
    CHESS_CLANG=""
    CHESS_TOOLCHAIN=""

    if [ -n "${CHESS_CLANG_OVERRIDE:-}" ] && [ -x "$CHESS_CLANG_OVERRIDE" ]; then
        CHESS_CLANG="$CHESS_CLANG_OVERRIDE"
        CHESS_TOOLCHAIN=override
        return 0
    fi

    for candidate in \
        "${ANDROID_NDK_HOME:-}" \
        "${ANDROID_NDK_ROOT:-}" \
        "${NDK:-}" \
        "${ANDROID_NDK:-}"; do
        [ -n "$candidate" ] || continue
        if clang="$(chess_ndk_clang "$candidate")"; then
            CHESS_CLANG="$clang"
            CHESS_TOOLCHAIN=ndk
            return 0
        fi
    done

    case "$host" in
        x86_64)
            CHESS_CLANG="$(chess_install_ndk)"
            CHESS_TOOLCHAIN=ndk
            ;;
        aarch64)
            if [ -z "${PREFIX:-}" ] || [ ! -d "$PREFIX/opt/ndk-multilib" ]; then
                chess_die "aarch64 hosts must use the Termux fallback (clang + ndk-multilib)"
            fi
            command -v clang >/dev/null 2>&1 || chess_die "Termux clang not found"
            CHESS_CLANG="$(command -v clang)"
            CHESS_TOOLCHAIN=termux
            ;;
        *)
            chess_die "unsupported host architecture: $host"
            ;;
    esac
}

chess_prepare_source() {
    CHESS_SRC="$CHESS_SOURCE_VENDORED"

    [ -f "$CHESS_SRC" ] || chess_die "missing source: $CHESS_SRC"

    if [ "$CHESS_OFFLINE" = "1" ]; then
        chess_log "Using vendored chessmngr.c (offline)"
        return 0
    fi

    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        chess_warn "curl/wget not found; using vendored chessmngr.c"
        return 0
    fi

    mkdir -p "$CHESS_TEMP_DIR"
    if chess_download "$CHESS_SOURCE_URL" "$CHESS_TEMP_DIR/chessmngr.c" 2>/dev/null &&
        [ -s "$CHESS_TEMP_DIR/chessmngr.c" ] &&
        grep -q '#include' "$CHESS_TEMP_DIR/chessmngr.c"; then
        CHESS_SRC="$CHESS_TEMP_DIR/chessmngr.c"
        chess_log "Fetched chessmngr.c from chessutils"
    else
        chess_warn "could not fetch chessmngr.c; using vendored copy"
    fi
}

chess_apk_ok() {
    local apk="$1"
    local pkg="${2:-org.fdroid.fdroid}"

    [ -s "$apk" ] || return 1
    command -v unzip >/dev/null 2>&1 || return 1
    unzip -l "$apk" >/dev/null 2>&1 || return 1
    unzip -p "$apk" AndroidManifest.xml 2>/dev/null | tr -d '\000' | grep -a -q "$pkg"
}

chess_prepare_fdroid() {
    local dir="$CHESS_TEMP_DIR/fdroid"
    local cache="$dir/F-Droid.apk"
    local priv_apk="$dir/F-DroidPrivilegedExtension.apk"
    local priv_xml="$dir/permissions_org.fdroid.fdroid.privileged.xml"
    local ota="$dir/priv-ota.zip"

    CHESS_FDROID_APK=""
    CHESS_FDROID_PRIV_APK=""
    CHESS_FDROID_PRIV_XML=""

    if [ "$CHESS_FDROID" != "1" ]; then
        chess_log "F-Droid disabled"
        return 0
    fi

    if ! command -v unzip >/dev/null 2>&1; then
        chess_warn "unzip not found; skipping F-Droid"
        return 0
    fi

    mkdir -p "$dir"

    if chess_apk_ok "$cache"; then
        CHESS_FDROID_APK="$cache"
        chess_log "Using cached F-Droid APK"
    elif [ "$CHESS_OFFLINE" = "1" ]; then
        chess_warn "F-Droid APK not cached; skipping main app (offline)"
    elif ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        chess_warn "curl/wget not found; skipping main app"
    else
        chess_log "Downloading F-Droid APK..."
        if chess_download "$CHESS_FDROID_URL" "$cache.tmp" && chess_apk_ok "$cache.tmp"; then
            mv -f "$cache.tmp" "$cache"
            CHESS_FDROID_APK="$cache"
            chess_log "Downloaded F-Droid APK"
        else
            rm -f "$cache.tmp"
            chess_warn "could not fetch F-Droid APK"
        fi
    fi

    local priv_cached=0
    if chess_apk_ok "$priv_apk" && [ -s "$priv_xml" ] &&
        grep -q 'INSTALL_PACKAGES' "$priv_xml"; then
        CHESS_FDROID_PRIV_APK="$priv_apk"
        CHESS_FDROID_PRIV_XML="$priv_xml"
        priv_cached=1
        chess_log "Using cached F-Droid Privileged Extension"
    fi

    if [ "$priv_cached" -eq 1 ] && [ -n "$CHESS_FDROID_APK" ]; then
        return 0
    fi

    if [ "$CHESS_OFFLINE" = "1" ]; then
        chess_warn "F-Droid Privileged Extension not cached; skipping (offline)"
        return 0
    fi

    if [ "$priv_cached" -eq 1 ]; then
        chess_log "Downloading F-Droid APK fallback from the OTA..."
    else
        chess_log "Downloading F-Droid Privileged Extension OTA..."
    fi
    if chess_download "$CHESS_FDROID_PRIV_OTA_URL" "$ota" && unzip -l "$ota" >/dev/null 2>&1 &&
        unzip -l "$ota" | grep -q 'F-DroidPrivilegedExtension.apk' &&
        unzip -l "$ota" | grep -q 'permissions_org.fdroid.fdroid.privileged.xml'; then
        unzip -p "$ota" 'F-DroidPrivilegedExtension.apk' > "$priv_apk.tmp" 2>/dev/null || true
        unzip -p "$ota" 'permissions_org.fdroid.fdroid.privileged.xml' > "$priv_xml.tmp" 2>/dev/null || true

        if chess_apk_ok "$priv_apk.tmp" && [ -s "$priv_xml.tmp" ] &&
            grep -q 'INSTALL_PACKAGES' "$priv_xml.tmp"; then
            mv -f "$priv_apk.tmp" "$priv_apk"
            mv -f "$priv_xml.tmp" "$priv_xml"
            CHESS_FDROID_PRIV_APK="$priv_apk"
            CHESS_FDROID_PRIV_XML="$priv_xml"
            chess_log "Downloaded F-Droid Privileged Extension"
        else
            rm -f "$priv_apk.tmp" "$priv_xml.tmp"
            chess_warn "F-Droid Privileged Extension payload is invalid"
        fi

        if [ -z "$CHESS_FDROID_APK" ]; then
            unzip -p "$ota" 'F-Droid.apk' > "$cache.tmp" 2>/dev/null || true
            if chess_apk_ok "$cache.tmp"; then
                mv -f "$cache.tmp" "$cache"
                CHESS_FDROID_APK="$cache"
                chess_log "Using F-Droid APK bundled in the OTA"
            else
                rm -f "$cache.tmp"
            fi
        fi
    else
        chess_warn "could not fetch F-Droid Privileged Extension"
    fi

    rm -f "$ota"
}

chess_clear_df1_pie() {
    local file="$1"
    local hex off pat taglen
    local spec
    command -v od >/dev/null 2>&1 || return 0
    command -v dd >/dev/null 2>&1 || return 0
    hex="$(od -An -v -tx1 "$file" | tr -d ' \n')"
    for spec in \
        'fbffff6f01000008:4' \
        'fbffff6f000000000100000800000000:8'; do
        pat="${spec%%:*}"
        taglen="${spec##*:}"
        case "$hex" in
            *"$pat"*) ;;
            *) continue ;;
        esac
        off="$(printf '%s' "$hex" | awk -v p="$pat" '{ i=index($0, p); if (i > 0) printf "%d", (i - 1) / 2; else print -1 }')"
        case "$off" in
            ''|-) return 0 ;;
        esac
        if [ "$taglen" = 4 ]; then
            printf '\001\000\000\000' | dd of="$file" bs=1 seek=$((off + 4)) count=4 conv=notrunc 2>/dev/null || return 0
        else
            printf '\001\000\000\000\000\000\000\000' | dd of="$file" bs=1 seek=$((off + 8)) count=8 conv=notrunc 2>/dev/null || return 0
        fi
        chess_log "Cleared DF_1_PIE linker flag (Android 7 compat)"
        return 0
    done
}

chess_compile() {
    local out
    local -a flags=(
        -O2
        -Wall
        -Wextra
        -fPIE
        -pie
        "-Wl,-z,relro,-z,now"
        -s
    )

    out="$CHESS_TEMP_DIR/chessmngr"

    chess_select_toolchain
    chess_prepare_source

    case "$ARCH" in
        armv7)
            flags+=(
                --target="armv7a-linux-androideabi${API}"
                -march=armv7-a
                -mfloat-abi=softfp
                -mfpu=vfpv3-d16
            )
            if [ "$CHESS_TOOLCHAIN" = "termux" ]; then
                local libdir="$PREFIX/opt/ndk-multilib/arm-linux-androideabi/lib"
                [ -d "$libdir" ] || chess_die "missing Termux ndk-multilib armv7 libraries"
                flags+=(-L"$libdir")
            fi
            ;;
        arm64)
            flags+=(
                --target="aarch64-linux-android${API}"
                -march=armv8-a
            )
            ;;
        *)
            chess_die "unsupported architecture: $ARCH"
            ;;
    esac

    mkdir -p "$CHESS_TEMP_DIR"
    chess_log "Toolchain: $CHESS_TOOLCHAIN ($CHESS_CLANG)"
    chess_log "Compiling chessmngr for ${ARCH} (API ${API})..."

    if ! "$CHESS_CLANG" "${flags[@]}" "$CHESS_SRC" -o "$out"; then
        if [ "$CHESS_SRC" != "$CHESS_SOURCE_VENDORED" ]; then
            chess_warn "downloaded chessmngr.c failed to compile; trying vendored copy"
            "$CHESS_CLANG" "${flags[@]}" "$CHESS_SOURCE_VENDORED" -o "$out" ||
                chess_die "chessmngr compilation failed"
        else
            chess_die "chessmngr compilation failed"
        fi
    fi
    [ -x "$out" ] || chess_die "chessmngr was not produced"

    if command -v file >/dev/null 2>&1; then
        chess_log "$(file -b "$out")"
    fi

    if command -v readelf >/dev/null 2>&1; then
        local header
        header="$(readelf -h "$out")"
        case "$ARCH" in
            armv7)
                grep -q 'Class:.*ELF32' <<< "$header" || chess_die "compiled binary is not ARMv7"
                grep -q 'Machine:.*ARM' <<< "$header" || chess_die "compiled binary is not ARMv7"
                ;;
            arm64)
                grep -q 'Class:.*ELF64' <<< "$header" || chess_die "compiled binary is not AArch64"
                grep -q 'Machine:.*AArch64' <<< "$header" || chess_die "compiled binary is not AArch64"
                ;;
        esac
    fi

    chess_clear_df1_pie "$out"
}

chess_magick() {
    if command -v magick >/dev/null 2>&1; then
        command -v magick
    elif command -v convert >/dev/null 2>&1; then
        command -v convert
    else
        chess_die "ImageMagick not found; install the 'imagemagick' package"
    fi
}

chess_bootanimation() {
    local out="$CHESS_TEMP_DIR/bootanimation.zip"
    local preview="$CHESS_BOOTANIM_PREVIEW"

    [ -f "$CHESS_ROOT/assets/logo.jpg" ] || chess_die "missing assets/logo.jpg"

    mkdir -p "$CHESS_BUILD_DIR" "$CHESS_TEMP_DIR"
    chess_log "Generating bootanimation for ${SCREEN_WIDTH}x${SCREEN_HEIGHT}..."
    bash "$CHESS_ROOT/tools/make_bootanimation.sh" \
        --logo "$CHESS_ROOT/assets/logo.jpg" \
        --device "$DEVICE" \
        --device-name "$DEVICE_NAME" \
        --width "$SCREEN_WIDTH" \
        --height "$SCREEN_HEIGHT" \
        --fps "$SCREEN_FPS" \
        --format "$FRAME_FORMAT" \
        --out "$out" \
        --preview "$preview" || chess_die "bootanimation generation failed"

    CHESS_BOOTANIM_ZIP="$out"
    cp "$out" "$CHESS_BOOTANIM_COPY"
    chess_checksum "$CHESS_BOOTANIM_COPY"
}

chess_stage() {
    local dest="$CHESS_WORKSPACE"
    local meta="$dest/META-INF/com/google/android"
    local rendered

    rm -rf "$dest"
    mkdir -p \
        "$meta" \
        "$dest/system/bin" \
        "$dest/system/chessdr0id" \
        "$dest/system/media"

    cp "$CHESS_TEMP_DIR/chessmngr" "$dest/system/bin/chessmngr"
    cp "$CHESS_ROOT/assets/wallpaper/chessdr0id-wallpaper.jpg" \
        "$dest/system/chessdr0id/wallpaper.jpg"
    chmod 0644 "$dest/system/chessdr0id/wallpaper.jpg"

    {
        printf 'CHESSDROID_VERSION=%s\n' "$VERSION"
        printf 'CHESSDROID_VERSION_CODE=%s\n' "$VERSION_CODE"
        printf 'CHESSDROID_DEVICE=%s\n' "$DEVICE"
        printf 'CHESSDROID_DEVICE_NAME=%s\n' "$DEVICE_NAME"
        printf 'CHESSDROID_ARCH=%s\n' "$ARCH"
        printf 'CHESSDROID_API=%s\n' "$API"
        printf 'CHESSDROID_MIN_SDK=%s\n' "$MIN_SDK"
        printf 'CHESSDROID_MAX_SDK=%s\n' "$MAX_SDK"
        printf 'CHESSDROID_CODENAME=%s\n' "$CODENAME"
        printf 'CHESSDROID_BUILD_DATE=%s\n' "$CHESS_BUILD_DATE"
        printf 'CHESSDROID_BUILD_ID=%s\n' "$CHESS_BUILD_ID"
        printf 'CHESSDROID_PACKAGE=recovery\n'
        printf 'CHESSDROID_WALLPAPER=1\n'
        printf 'CHESSDROID_FDROID=%s\n' "$([ -n "${CHESS_FDROID_APK:-}" ] && echo 1 || echo 0)"
        printf 'CHESSDROID_FDROID_PRIVILEGED=%s\n' "$([ -n "${CHESS_FDROID_PRIV_APK:-}" ] && echo 1 || echo 0)"
        printf 'CHESSDROID_DEBUG_TOOLS=%s\n' "$CHESS_DEBUG_TOOLS"
        printf 'CHESSDROID_GOOGLE_SANS=%s\n' "$CHESS_GOOGLE_SANS"
        printf 'CHESSDROID_THEME=%s\n' "$CHESS_THEME"
        printf 'CHESSDROID_EXTRA_APPS=%s\n' "${#CHESS_EXTRA_APPS[@]}"
        printf 'CHESSDROID_OVERLAYS=%s\n' "${#CHESS_OVERLAYS[@]}"
    } > "$dest/system/chessdr0id/info.env"

    if [ "$CHESS_NO_BOOTANIM" = "0" ]; then
        cp "$CHESS_BOOTANIM_ZIP" "$dest/system/media/bootanimation.zip"
    fi

    if [ -n "${CHESS_FDROID_APK:-}" ]; then
        mkdir -p "$dest/system/app/F-Droid"
        cp "$CHESS_FDROID_APK" "$dest/system/app/F-Droid/F-Droid.apk"
    fi

    if [ -n "${CHESS_FDROID_PRIV_APK:-}" ] && [ -n "${CHESS_FDROID_PRIV_XML:-}" ]; then
        mkdir -p \
            "$dest/system/priv-app/F-DroidPrivilegedExtension" \
            "$dest/system/etc/permissions"
        cp "$CHESS_FDROID_PRIV_APK" \
            "$dest/system/priv-app/F-DroidPrivilegedExtension/F-DroidPrivilegedExtension.apk"
        cp "$CHESS_FDROID_PRIV_XML" \
            "$dest/system/etc/permissions/permissions_org.fdroid.fdroid.privileged.xml"
    fi

    if [ "$CHESS_DEBUG_TOOLS" = "1" ]; then
        cp "$CHESS_ROOT/common/bin/chessdbg" "$dest/system/bin/chessdbg"
        chmod 0755 "$dest/system/bin/chessdbg"
    fi

    if [ "$CHESS_GOOGLE_SANS" = "1" ]; then
        local srcfont
        mkdir -p "$dest/system/chessdr0id/fonts"
        for srcfont in Regular Bold Italic BoldItalic; do
            [ -f "$CHESS_ROOT/assets/fonts/google-sans/GoogleSans-$srcfont.ttf" ] ||
                chess_die "missing font asset: GoogleSans-$srcfont.ttf"
            cp "$CHESS_ROOT/assets/fonts/google-sans/GoogleSans-$srcfont.ttf" \
                "$dest/system/chessdr0id/fonts/"
            chmod 0644 "$dest/system/chessdr0id/fonts/GoogleSans-$srcfont.ttf"
        done
        cp "$CHESS_ROOT/assets/fonts/google-sans/OFL.txt" \
            "$dest/system/chessdr0id/fonts/OFL.txt"
        chmod 0644 "$dest/system/chessdr0id/fonts/OFL.txt"
        {
            printf 'Roboto-Regular.ttf GoogleSans-Regular.ttf\n'
            printf 'Roboto-Bold.ttf GoogleSans-Bold.ttf\n'
            printf 'Roboto-Italic.ttf GoogleSans-Italic.ttf\n'
            printf 'Roboto-BoldItalic.ttf GoogleSans-BoldItalic.ttf\n'
        } > "$dest/system/chessdr0id/fonts.list"
    fi

    : > "$dest/system/chessdr0id/apps.list"
    if [ "${#CHESS_EXTRA_APPS[@]}" -gt 0 ]; then
        local apk name
        for apk in "${CHESS_EXTRA_APPS[@]}"; do
            [ -f "$apk" ] || chess_die "extra app not found: $apk"
            unzip -l "$apk" >/dev/null 2>&1 || chess_die "invalid APK: $apk"
            name="$(chess_pkg_name "$apk")"
            [ -n "$name" ] || chess_die "invalid APK name: $apk"
            mkdir -p "$dest/system/app/$name"
            cp "$apk" "$dest/system/app/$name/$name.apk"
            chmod 0755 "$dest/system/app" "$dest/system/app/$name"
            chmod 0644 "$dest/system/app/$name/$name.apk"
            printf '%s\n' "$name" >> "$dest/system/chessdr0id/apps.list"
        done
    fi

    : > "$dest/system/chessdr0id/overlays.list"
    if [ "${#CHESS_OVERLAYS[@]}" -gt 0 ]; then
        local ov name
        mkdir -p "$dest/system/overlay"
        for ov in "${CHESS_OVERLAYS[@]}"; do
            [ -f "$ov" ] || chess_die "overlay not found: $ov"
            unzip -l "$ov" >/dev/null 2>&1 || chess_die "invalid overlay APK: $ov"
            name="$(chess_pkg_name "$ov")"
            [ -n "$name" ] || chess_die "invalid overlay name: $ov"
            cp "$ov" "$dest/system/overlay/$name.apk"
            chmod 0755 "$dest/system/overlay"
            chmod 0644 "$dest/system/overlay/$name.apk"
            printf '%s\n' "$name.apk" >> "$dest/system/chessdr0id/overlays.list"
        done
    fi

    rendered="$(cat "$CHESS_ROOT/common/recovery/update-binary.in")"
    rendered="${rendered//@DEVICES@/$MODELS}"
    rendered="${rendered//@DEVICE@/$DEVICE}"
    rendered="${rendered//@DEVICE_NAME@/$DEVICE_NAME}"
    rendered="${rendered//@VERSION@/$VERSION}"
    rendered="${rendered//@VERSION_CODE@/$VERSION_CODE}"
    rendered="${rendered//@ARCH@/$ARCH}"
    rendered="${rendered//@API@/$API}"
    rendered="${rendered//@MIN_SDK@/$MIN_SDK}"
    rendered="${rendered//@MAX_SDK@/$MAX_SDK}"
    rendered="${rendered//@CODENAME@/$CODENAME}"
    rendered="${rendered//@BUILD_DATE@/$CHESS_BUILD_DATE}"
    rendered="${rendered//@BUILD_ID@/$CHESS_BUILD_ID}"
    printf '%s\n' "$rendered" > "$meta/update-binary"

    : > "$meta/updater-script"

    chmod 0755 \
        "$dest/system/bin/chessmngr" \
        "$meta/update-binary"
    chmod 0644 \
        "$dest/system/chessdr0id/info.env" \
        "$meta/updater-script"

    if [ -f "$dest/system/media/bootanimation.zip" ]; then
        chmod 0644 "$dest/system/media/bootanimation.zip"
    fi
    if [ -f "$dest/system/app/F-Droid/F-Droid.apk" ]; then
        chmod 0755 "$dest/system/app" "$dest/system/app/F-Droid"
        chmod 0644 "$dest/system/app/F-Droid/F-Droid.apk"
    fi
    if [ -f "$dest/system/priv-app/F-DroidPrivilegedExtension/F-DroidPrivilegedExtension.apk" ]; then
        chmod 0755 "$dest/system/priv-app" "$dest/system/priv-app/F-DroidPrivilegedExtension"
        chmod 0755 "$dest/system/etc" "$dest/system/etc/permissions"
        chmod 0644 "$dest/system/priv-app/F-DroidPrivilegedExtension/F-DroidPrivilegedExtension.apk"
        chmod 0644 "$dest/system/etc/permissions/permissions_org.fdroid.fdroid.privileged.xml"
    fi

}

chess_zip_stage() {
    local stage="$1"
    local out="$2"

    rm -f "$out"
    ( cd "$stage" && zip -qr -X "$out" . ) || chess_die "failed to create $out"
    [ -f "$out" ] || chess_die "package was not created"
}

chess_checksum() {
    local file="$1"
    local sum

    sum="$(sha256sum "$file" | awk '{print $1}')"
    printf '%s  %s\n' "$sum" "$(basename "$file")" > "$file.sha256"
}

chess_package() {
    local dest="$CHESS_WORKSPACE"

    chess_log "Packaging recovery package..."
    mkdir -p "$CHESS_BUILD_DIR"
    chess_zip_stage "$dest" "$CHESS_OUTPUT"
    chess_checksum "$CHESS_OUTPUT"
}

chess_stage_uninstall() {
    local dest="$CHESS_TEMP_DIR/uninstall-$DEVICE"
    local meta="$dest/META-INF/com/google/android"
    local rendered

    rm -rf "$dest"
    mkdir -p "$meta"

    rendered="$(cat "$CHESS_ROOT/common/recovery/update-binary-uninstall.in")"
    rendered="${rendered//@DEVICES@/$MODELS}"
    rendered="${rendered//@DEVICE@/$DEVICE}"
    rendered="${rendered//@DEVICE_NAME@/$DEVICE_NAME}"
    rendered="${rendered//@VERSION@/$VERSION}"
    rendered="${rendered//@VERSION_CODE@/$VERSION_CODE}"
    rendered="${rendered//@MIN_SDK@/$MIN_SDK}"
    rendered="${rendered//@MAX_SDK@/$MAX_SDK}"
    rendered="${rendered//@CODENAME@/$CODENAME}"
    printf '%s\n' "$rendered" > "$meta/update-binary"
    : > "$meta/updater-script"

    chmod 0755 "$meta/update-binary"
    chmod 0644 "$meta/updater-script"

    CHESS_UNINSTALL_STAGE="$dest"
}

chess_package_uninstall() {
    chess_log "Packaging uninstall package..."
    chess_stage_uninstall
    chess_zip_stage "$CHESS_UNINSTALL_STAGE" "$CHESS_UNINSTALL"
    chess_checksum "$CHESS_UNINSTALL"
}

chess_manifest() {
    local out="$CHESS_MANIFEST"
    local pkg_sha=""
    local uninstall_sha=""

    pkg_sha="$(sha256sum "$CHESS_OUTPUT" | awk '{print $1}')"
    if [ -f "$CHESS_UNINSTALL" ]; then
        uninstall_sha="$(sha256sum "$CHESS_UNINSTALL" | awk '{print $1}')"
    fi

    {
        printf '{\n'
        printf '  "device": "%s",\n' "$DEVICE"
        printf '  "device_name": "%s",\n' "$DEVICE_NAME"
        printf '  "models": "%s",\n' "$MODELS"
        printf '  "version": "%s",\n' "$VERSION"
        printf '  "version_code": %s,\n' "$VERSION_CODE"
        printf '  "build_id": "%s",\n' "$CHESS_BUILD_ID"
        printf '  "build_date": "%s",\n' "$CHESS_BUILD_DATE"
        printf '  "arch": "%s",\n' "$ARCH"
        printf '  "api": %s,\n' "$API"
        printf '  "min_sdk": %s,\n' "$MIN_SDK"
        printf '  "max_sdk": %s,\n' "$MAX_SDK"
        printf '  "codename": "%s",\n' "$CODENAME"
        printf '  "bootanimation": %s,\n' "$([ "$CHESS_NO_BOOTANIM" = "0" ] && echo true || echo false)"
        printf '  "bootanimation_zip": "%s",\n' "$([ "$CHESS_NO_BOOTANIM" = "0" ] && basename "${CHESS_BOOTANIM_COPY:-}" || echo "")"
        printf '  "bootanimation_preview": "%s",\n' "$([ "$CHESS_NO_BOOTANIM" = "0" ] && basename "$CHESS_BOOTANIM_PREVIEW" || echo "")"
        printf '  "fdroid": %s,\n' "$([ -n "${CHESS_FDROID_APK:-}" ] && echo true || echo false)"
        printf '  "fdroid_sha256": "%s",\n' "$([ -n "${CHESS_FDROID_APK:-}" ] && sha256sum "$CHESS_FDROID_APK" | awk '{print $1}' || echo "")"
        printf '  "fdroid_privileged": %s,\n' "$([ -n "${CHESS_FDROID_PRIV_APK:-}" ] && echo true || echo false)"
        printf '  "fdroid_privileged_sha256": "%s",\n' "$([ -n "${CHESS_FDROID_PRIV_APK:-}" ] && sha256sum "$CHESS_FDROID_PRIV_APK" | awk '{print $1}' || echo "")"
        printf '  "fdroid_privileged_xml_sha256": "%s",\n' "$([ -n "${CHESS_FDROID_PRIV_XML:-}" ] && sha256sum "$CHESS_FDROID_PRIV_XML" | awk '{print $1}' || echo "")"
        printf '  "extra_apps": %s,\n' "${#CHESS_EXTRA_APPS[@]}"
        printf '  "overlays": %s,\n' "${#CHESS_OVERLAYS[@]}"
        printf '  "debug_tools": %s,\n' "$([ "$CHESS_DEBUG_TOOLS" = "1" ] && echo true || echo false)"
        printf '  "google_sans": %s,\n' "$([ "$CHESS_GOOGLE_SANS" = "1" ] && echo true || echo false)"
        printf '  "theme": %s,\n' "$([ "$CHESS_THEME" = "1" ] && echo true || echo false)"
        printf '  "wallpaper": true,\n'
        printf '  "package": "%s",\n' "$(basename "$CHESS_OUTPUT")"
        printf '  "sha256": "%s",\n' "$pkg_sha"
        printf '  "uninstall": "%s",\n' "$([ -n "$uninstall_sha" ] && basename "$CHESS_UNINSTALL" || echo "")"
        printf '  "uninstall_sha256": "%s"\n' "$uninstall_sha"
        printf '}\n'
    } > "$out"
}

chess_theme_android_jar() {
    local jar="$CHESS_TEMP_DIR/framework/android-$API.jar"
    local archive url

    if [ -n "${CHESS_ANDROID_JAR:-}" ]; then
        [ -f "$CHESS_ANDROID_JAR" ] || chess_die "CHESS_ANDROID_JAR not found: $CHESS_ANDROID_JAR"
        printf '%s\n' "$CHESS_ANDROID_JAR"
        return 0
    fi
    if [ -s "$jar" ]; then
        printf '%s\n' "$jar"
        return 0
    fi

    case "$API" in
        24) archive="platform-24_r02.zip" ;;
        25) archive="platform-25_r03.zip" ;;
        *) chess_die "theme overlays are only configured for API 24-25 (got $API)" ;;
    esac

    if [ "$CHESS_OFFLINE" = "1" ]; then
        chess_die "android.jar for API $API is not cached; run once online or set CHESS_ANDROID_JAR"
    fi

    chess_require unzip
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        chess_die "curl or wget is required to download android.jar"
    fi

    mkdir -p "$CHESS_TEMP_DIR/framework"
    url="https://dl.google.com/android/repository/$archive"
    chess_log "Downloading Android platform $API (android.jar)..." >&2
    chess_download "$url" "$CHESS_TEMP_DIR/framework/$archive" ||
        chess_die "failed to download $url"

    unzip -p "$CHESS_TEMP_DIR/framework/$archive" 'android-*/android.jar' > "$jar.tmp" ||
        chess_die "failed to extract android.jar from $archive"
    [ -s "$jar.tmp" ] || chess_die "android.jar not found inside $archive"
    mv "$jar.tmp" "$jar"
    rm -f "$CHESS_TEMP_DIR/framework/$archive"

    printf '%s\n' "$jar"
}

chess_theme_keystore() {
    local ks="${CHESS_KEYSTORE:-$CHESS_TEMP_DIR/keystore/chessdr0id.jks}"

    if [ -f "$ks" ]; then
        printf '%s\n' "$ks"
        return 0
    fi

    chess_require keytool
    mkdir -p "$(dirname -- "$ks")"
    chess_log "Generating overlay signing key..." >&2
    keytool -genkeypair \
        -keystore "$ks" \
        -storepass "$CHESS_KEYSTORE_PASS" \
        -keypass "$CHESS_KEYSTORE_PASS" \
        -alias "$CHESS_KEY_ALIAS" \
        -keyalg RSA \
        -keysize 2048 \
        -validity 10000 \
        -dname 'CN=chessdr0id, O=chessdr0id, C=BR' >/dev/null ||
        chess_die "failed to generate overlay keystore"
    chmod 0600 "$ks"

    printf '%s\n' "$ks"
}

chess_build_overlays() {
    local jar ks out src name work signed

    chess_require aapt2
    chess_require apksigner
    jar="$(chess_theme_android_jar)"
    ks="$(chess_theme_keystore)"
    out="$CHESS_TEMP_DIR/overlays"
    mkdir -p "$out"
    rm -rf "${out:?}"/*

    for src in "$CHESS_ROOT"/overlays/*/; do
        [ -f "$src/AndroidManifest.xml" ] || continue
        [ -d "$src/res" ] || chess_die "theme overlay missing res/: $src"
        name="$(basename -- "$src")"
        work="$out/work-$name"
        mkdir -p "$work"

        chess_log "Building theme overlay: $name"
        aapt2 compile --dir "$src/res" -o "$work/resources.zip" ||
            chess_die "aapt2 compile failed for overlay $name"
        aapt2 link \
            -o "$work/unsigned.apk" \
            --manifest "$src/AndroidManifest.xml" \
            -R "$work/resources.zip" \
            -I "$jar" \
            --auto-add-overlay ||
            chess_die "aapt2 link failed for overlay $name"

        signed="$out/chessdr0id-theme-$name.apk"
        apksigner sign \
            --ks "$ks" \
            --ks-pass "pass:$CHESS_KEYSTORE_PASS" \
            --key-pass "pass:$CHESS_KEYSTORE_PASS" \
            --min-sdk-version "$MIN_SDK" \
            --max-sdk-version "$MAX_SDK" \
            --v4-signing-enabled false \
            --out "$signed" \
            "$work/unsigned.apk" >/dev/null ||
            chess_die "apksigner failed for overlay $name"

        rm -rf "$work"
        CHESS_OVERLAYS+=("$signed")
    done
}

chess_summary() {
    printf '\n'
    printf '======================================\n'
    printf ' ChessDroid build completed\n'
    printf '   Device: %s (%s)\n' "$DEVICE" "$DEVICE_NAME"
    printf '   Version: %s (%s)\n' "$VERSION" "$CHESS_BUILD_ID"
    printf '   Codename: %s\n' "${CODENAME:-none}"
    printf '   Arch: %s, API: %s, SDK: %s-%s\n' "$ARCH" "$API" "$MIN_SDK" "$MAX_SDK"
    printf '   Screen: %sx%s @ %sfps\n' "$SCREEN_WIDTH" "$SCREEN_HEIGHT" "$SCREEN_FPS"
    printf '   Package: %s\n' "$CHESS_OUTPUT"
    printf '   SHA256: %s\n' "$(sha256sum "$CHESS_OUTPUT" | awk '{print $1}')"
    if [ -n "${CHESS_BOOTANIM_COPY:-}" ] && [ -f "$CHESS_BOOTANIM_COPY" ]; then
        printf '   Bootanimation: %s\n' "$CHESS_BOOTANIM_COPY"
        printf '   Preview: %s\n' "$CHESS_BOOTANIM_PREVIEW"
    fi
    if [ -f "$CHESS_UNINSTALL" ]; then
        printf '   Uninstall: %s\n' "$CHESS_UNINSTALL"
    fi
    if [ -n "${CHESS_FDROID_APK:-}" ]; then
        printf '   F-Droid: included (%s)\n' "$(sha256sum "$CHESS_FDROID_APK" | awk '{print $1}')"
    else
        printf '   F-Droid: not included\n'
    fi
    if [ -n "${CHESS_FDROID_PRIV_APK:-}" ]; then
        printf '   Privileged Extension: included\n'
    else
        printf '   Privileged Extension: not included\n'
    fi
    if [ "${#CHESS_EXTRA_APPS[@]}" -gt 0 ]; then
        printf '   Extra apps: %s\n' "${#CHESS_EXTRA_APPS[@]}"
    fi
    if [ "${#CHESS_OVERLAYS[@]}" -gt 0 ]; then
        printf '   Overlays: %s\n' "${#CHESS_OVERLAYS[@]}"
    fi
    printf '   Debug tools (chessdbg): %s\n' "$([ "$CHESS_DEBUG_TOOLS" = "1" ] && echo included || echo disabled)"
    printf '   Google Sans font: %s\n' "$([ "$CHESS_GOOGLE_SANS" = "1" ] && echo included || echo stock)"
    printf '   Theme overlays: %s\n' "$([ "$CHESS_THEME" = "1" ] && echo included || echo disabled)"
    printf '   Wallpaper: bundled (asks in recovery)\n'
    printf '   Manifest: %s\n' "$CHESS_MANIFEST"
    if [ "${AB_DEVICE:-0}" = "1" ]; then
        printf '   Note: A/B device; use a recovery that mounts logical system partitions.\n'
    fi
    printf '======================================\n'
}

chess_build() {
    chess_parse_flags "$@"
    chess_init

    if [ "$CHESS_NO_UNINSTALL" = "1" ]; then
        rm -f "$CHESS_UNINSTALL" "$CHESS_UNINSTALL.sha256"
    fi
    if [ "$CHESS_NO_BOOTANIM" = "1" ]; then
        rm -f \
            "$CHESS_BOOTANIM_COPY" \
            "$CHESS_BOOTANIM_COPY.sha256" \
            "$CHESS_BOOTANIM_PREVIEW"
    fi

    if [ "$CHESS_BOOTANIM_ONLY" = "1" ]; then
        chess_bootanimation
        chess_log "Bootanimation: $CHESS_BOOTANIM_ZIP"
        return 0
    fi

    chess_require zip
    chess_require sha256sum
    chess_require awk
    if [ "$CHESS_NO_BOOTANIM" = "0" ]; then
        chess_magick >/dev/null
    fi

    mkdir -p "$CHESS_BUILD_DIR" "$CHESS_TEMP_DIR"

    chess_compile

    if [ "$CHESS_THEME" = "1" ]; then
        chess_build_overlays
    fi

    if [ "$CHESS_NO_BOOTANIM" = "0" ]; then
        chess_bootanimation
    else
        CHESS_BOOTANIM_ZIP=""
    fi

    chess_prepare_fdroid
    chess_stage
    chess_package

    if [ "$CHESS_NO_UNINSTALL" = "0" ]; then
        chess_package_uninstall
    fi

    chess_manifest
    chess_summary
}
