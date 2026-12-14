#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

DEVICES=(harpia athene osprey surnia otus merlin lux)

usage() {
    printf 'ChessDroid recovery package builder\n\n'
    printf 'Usage: ./build.sh [device|all] [options]\n\n'
    printf 'Devices:\n'
    list_devices
    printf '\nOptions:\n'
    printf '  -l, --list            List supported devices\n'
    printf '  -c, --clean           Remove build and temp directories\n'
    printf '      --no-bootanim     Build without bootanimation\n'
    printf '      --no-uninstall    Do not build the uninstall package\n'
    printf '      --bootanim-only   Only regenerate the bootanimation\n'
    printf '      --offline         Use the vendored chessmngr.c (no download)\n'
    printf '      --no-fdroid       Do not bundle the F-Droid APK\n'
    printf '      --app <apk>       Bundle an extra APK (repeatable)\n'
    printf '      --overlay <apk>   Bundle an RRO overlay APK (repeatable)\n'
    printf '      --no-debug-tools  Do not install chessdbg (ADB/Wi-Fi toggle)\n'
    printf '      --google-sans     Replace Roboto with Google Sans (default)\n'
    printf '      --no-google-sans  Keep the stock Roboto fonts\n'
    printf '      --build-overlays  Compile clock/status bar overlays on the host\n'
    printf '      --no-theme        Do not build the theme overlays\n'
    printf '      --doctor          Check host dependencies\n'
    printf '  -h, --help            Show this help\n'
    printf '\nToolchain:\n'
    printf '  x86_64  Android NDK (downloaded to temp/ on first build)\n'
    printf '  aarch64 Termux fallback (clang + ndk-multilib + chessutils)\n'
    printf '\nExamples:\n'
    printf '  ./build.sh harpia\n'
    printf '  ./build.sh all --no-bootanim\n'
    printf '  ./build.sh osprey --bootanim-only\n'
}

list_devices() {
    local device name
    for device in "${DEVICES[@]}"; do
        name="$(sed -n 's/^DEVICE_NAME=//p' "$device/chess.sh" 2>/dev/null | head -n 1)"
        name="${name%\"}"
        name="${name#\"}"
        printf '  %-10s %s\n' "$device" "${name:-$device}"
    done
}

doctor() {
    local failed=0
    local cmd host clang ndk_found
    host="$(uname -m)"
    printf '  host    %s\n' "$host"

    for cmd in bash zip unzip sha256sum awk sed date; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '  ok      %s\n' "$cmd"
        else
            printf '  missing %s\n' "$cmd"
            failed=1
        fi
    done

    case "$host" in
        x86_64|amd64)
            printf '  mode    x86_64 main (Android NDK)\n'
            if command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1; then
                printf '  ok      curl/wget\n'
            else
                printf '  missing curl or wget (required to fetch the NDK)\n'
                failed=1
            fi

            ndk_found=0
            for clang in \
                "${ANDROID_NDK_HOME:-}" \
                "${ANDROID_NDK_ROOT:-}" \
                "${NDK:-}" \
                "${ANDROID_NDK:-}"; do
                [ -n "$clang" ] || continue
                if [ -x "$clang/toolchains/llvm/prebuilt/linux-x86_64/bin/clang" ]; then
                    printf '  ok      Android NDK (%s)\n' "$clang"
                    ndk_found=1
                    break
                fi
            done
            if [ "$ndk_found" = 0 ]; then
                for clang in "$ROOT"/temp/android-ndk-*/toolchains/llvm/prebuilt/*/bin/clang; do
                    if [ -x "$clang" ]; then
                        printf '  ok      cached NDK (%s)\n' "$clang"
                        ndk_found=1
                        break
                    fi
                done
            fi
            if [ "$ndk_found" = 0 ]; then
                printf '  note    Android NDK will be downloaded to temp/ on first build\n'
            fi
            ;;
        aarch64|arm64)
            printf '  mode    Termux fallback\n'
            if command -v clang >/dev/null 2>&1; then
                printf '  ok      clang (%s)\n' "$(clang --version | head -n 1)"
            else
                printf '  missing Termux clang\n'
                failed=1
            fi
            if [ -d "${PREFIX:-/nonexistent}/opt/ndk-multilib/arm-linux-androideabi/lib" ]; then
                printf '  ok      ndk-multilib armv7 libraries\n'
            else
                printf '  missing ndk-multilib armv7 libraries\n'
                failed=1
            fi
            ;;
        *)
            printf '  unsupported host architecture: %s\n' "$host"
            failed=1
            ;;
    esac

    if command -v magick >/dev/null 2>&1; then
        printf '  ok      magick (%s)\n' "$(magick -version | head -n 1)"
    elif command -v convert >/dev/null 2>&1; then
        printf '  ok      convert\n'
    else
        printf '  missing ImageMagick\n'
        failed=1
    fi

    for cmd in aapt2 apksigner keytool; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '  ok      %s\n' "$cmd"
        else
            printf '  missing %s (required for theme overlays)\n' "$cmd"
            failed=1
        fi
    done
    if [ -s "$ROOT/temp/framework/android-24.jar" ] || [ -s "$ROOT/temp/framework/android-25.jar" ]; then
        printf '  ok      android.jar (cached)\n'
    else
        printf '  note    android.jar will be downloaded on first theme build\n'
    fi

    if [ -f "$ROOT/assets/logo.jpg" ]; then
        printf '  ok      assets/logo.jpg\n'
    else
        printf '  missing assets/logo.jpg\n'
        failed=1
    fi

    if [ -s "$ROOT/temp/fdroid/F-Droid.apk" ]; then
        printf '  ok      F-Droid APK (cached)\n'
    else
        printf '  note    F-Droid APK will be downloaded on first build\n'
    fi

    if [ -s "$ROOT/temp/fdroid/F-DroidPrivilegedExtension.apk" ] &&
        [ -s "$ROOT/temp/fdroid/permissions_org.fdroid.fdroid.privileged.xml" ]; then
        printf '  ok      F-Droid Privileged Extension (cached)\n'
    else
        printf '  note    F-Droid Privileged Extension will be downloaded on first build\n'
    fi

    return "$failed"
}

select_device() {
    local reply i
    printf 'Select a device:\n'
    i=1
    for device in "${DEVICES[@]}"; do
        printf '  %d) %s\n' "$i" "$device"
        i=$((i + 1))
    done
    printf '  a) all\n'
    printf 'Device: '
    read -r reply

    case "$reply" in
        a|A|all)
            printf '%s\n' "${DEVICES[@]}"
            ;;
        '')
            printf 'No device selected.\n' >&2
            exit 1
            ;;
        *[!0-9]*)
            for device in "${DEVICES[@]}"; do
                if [ "$reply" = "$device" ]; then
                    printf '%s\n' "$device"
                    return 0
                fi
            done
            printf 'Unknown device: %s\n' "$reply" >&2
            exit 1
            ;;
        *)
            if [ "$reply" -ge 1 ] && [ "$reply" -le "${#DEVICES[@]}" ]; then
                printf '%s\n' "${DEVICES[$((reply - 1))]}"
            else
                printf 'Invalid selection: %s\n' "$reply" >&2
                exit 1
            fi
            ;;
    esac
}

export CHESS_NO_BOOTANIM=0
export CHESS_NO_UNINSTALL=0
export CHESS_BOOTANIM_ONLY=0
export CHESS_OFFLINE=0
export CHESS_FDROID=1
export CHESS_DEBUG_TOOLS=1
export CHESS_GOOGLE_SANS=1

TARGETS=()
PASS_ARGS=()

while (($#)); do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -l|--list)
            list_devices
            exit 0
            ;;
        -c|--clean)
            rm -rf "$ROOT/build" "$ROOT/temp"
            printf '[chessdr0id] build and temp directories removed\n'
            exit 0
            ;;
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
            [ $# -ge 2 ] || {
                printf '--app requires an APK path\n' >&2
                exit 2
            }
            PASS_ARGS+=("--app" "$2")
            shift
            ;;
        --overlay)
            [ $# -ge 2 ] || {
                printf '--overlay requires an APK path\n' >&2
                exit 2
            }
            PASS_ARGS+=("--overlay" "$2")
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
        --build-overlays)
            PASS_ARGS+=("--build-overlays")
            ;;
        --theme)
            PASS_ARGS+=("--theme")
            ;;
        --no-theme)
            PASS_ARGS+=("--no-theme")
            ;;
        --doctor)
            doctor
            exit $?
            ;;
        -*)
            printf 'Unknown option: %s\n' "$1" >&2
            exit 2
            ;;
        all)
            TARGETS+=("${DEVICES[@]}")
            ;;
        *)
            TARGETS+=("$1")
            ;;
    esac
    shift
done

if [ "${#TARGETS[@]}" -eq 0 ]; then
    selection="$(select_device)"
    mapfile -t TARGETS <<< "$selection"
fi

for target in "${TARGETS[@]}"; do
    if [ ! -f "$ROOT/$target/chess.sh" ]; then
        printf 'Unknown device: %s\n' "$target" >&2
        printf 'Run ./build.sh --list to see supported devices.\n' >&2
        exit 2
    fi
done

for target in "${TARGETS[@]}"; do
    printf '\n[chessdr0id] Building %s\n' "$target"
    bash "$ROOT/$target/chess.sh" "${PASS_ARGS[@]}"
done

printf '\n[chessdr0id] All requested builds finished\n'
