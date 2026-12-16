#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

source "$ROOT/lib/common.sh"

DEVICES=(harpia athene osprey surnia otus merlin lux cedric potter montana sanders evert)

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
    printf '      --offline         Do not download missing dependencies\n'
    printf '      --no-fdroid       Do not bundle the F-Droid APK\n'
    printf '      --app <apk>       Bundle an extra APK (repeatable)\n'
    printf '      --no-app          Do not build/bundle ChessManager.apk\n'
    printf '      --with-app        Build/bundle ChessManager.apk (default)\n'
    printf '      --app-src <dir>   ChessManager source directory\n'
    printf '      --app-keystore <jks>  Keystore used to sign ChessManager.apk\n'
    printf '      --app-key-alias <alias> Key alias for ChessManager.apk\n'
    printf '      --overlay <apk>   Bundle an RRO overlay APK (repeatable)\n'
    printf '      --google-sans     Replace Roboto with Google Sans (default)\n'
    printf '      --no-google-sans  Keep the stock Roboto fonts\n'
    printf '      --build-overlays  Compile clock/status bar overlays on the host\n'
    printf '      --no-theme        Do not build the theme overlays\n'
    printf '      --doctor          Check host dependencies\n'
    printf '  -h, --help            Show this help\n'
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
    local cmd host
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

    if command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1; then
        printf '  ok      curl/wget\n'
    else
        printf '  note    curl or wget not found (needed for first downloads)\n'
    fi

    if command -v magick >/dev/null 2>&1; then
        printf '  ok      magick (%s)\n' "$(magick -version | head -n 1)"
    elif command -v convert >/dev/null 2>&1; then
        printf '  ok      convert\n'
    else
        printf '  missing ImageMagick\n'
        failed=1
    fi

    for cmd in aapt2 apksigner keytool javac d8; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '  ok      %s\n' "$cmd"
        else
            printf '  missing %s (required for overlays and ChessManager)\n' "$cmd"
            failed=1
        fi
    done
    if [ -f "${CHESS_APP_SRC:-$ROOT/../android_packages_apps_ChessManager}/AndroidManifest.xml" ]; then
        printf '  ok      ChessManager source\n'
    else
        printf '  note    ChessManager source not found (clone android_packages_apps_ChessManager or set CHESS_APP_SRC)\n'
    fi
    if [ -s "$ROOT/temp/framework/android-24.jar" ] || [ -s "$ROOT/temp/framework/android-25.jar" ] ||
        [ -s "$ROOT/temp/framework/android-26.jar" ] || [ -s "$ROOT/temp/framework/android-27.jar" ]; then
        printf '  ok      android.jar (cached)\n'
    else
        printf '  note    android.jar will be downloaded on the first app/theme build\n'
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
export CHESS_GOOGLE_SANS=1
export CHESS_APP="${CHESS_APP:-1}"
export CHESS_APP_SRC="${CHESS_APP_SRC:-$ROOT/../android_packages_apps_ChessManager}"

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
        --no-app)
            CHESS_APP=0
            PASS_ARGS+=("--no-app")
            ;;
        --with-app)
            CHESS_APP=1
            PASS_ARGS+=("--with-app")
            ;;
        --app-src)
            [ $# -ge 2 ] || {
                printf -- '--app-src requires a directory\n' >&2
                exit 2
            }
            CHESS_APP_SRC="$2"
            export CHESS_APP_SRC
            PASS_ARGS+=("--app-src" "$2")
            shift
            ;;
        --app-keystore)
            [ $# -ge 2 ] || {
                printf -- '--app-keystore requires a .jks path\n' >&2
                exit 2
            }
            CHESS_APP_KEYSTORE="$2"
            export CHESS_APP_KEYSTORE
            PASS_ARGS+=("--app-keystore" "$2")
            shift
            ;;
        --app-key-alias)
            [ $# -ge 2 ] || {
                printf -- '--app-key-alias requires an alias\n' >&2
                exit 2
            }
            CHESS_APP_KEY_ALIAS="$2"
            export CHESS_APP_KEY_ALIAS
            PASS_ARGS+=("--app-key-alias" "$2")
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

if [ "${CHESS_APP:-1}" = "1" ] && [ "${CHESS_BOOTANIM_ONLY:-0}" != "1" ]; then
    if [ ! -f "$CHESS_APP_SRC/AndroidManifest.xml" ]; then
        printf 'ChessManager source not found: %s\n' "$CHESS_APP_SRC" >&2
        printf 'Clone android_packages_apps_ChessManager next to chessbu1ld, set CHESS_APP_SRC, or pass --no-app.\n' >&2
        exit 2
    fi
    chess_app_keystore >/dev/null
fi

for target in "${TARGETS[@]}"; do
    printf '\n[chessdr0id] Building %s\n' "$target"
    bash "$ROOT/$target/chess.sh" "${PASS_ARGS[@]}"
done

printf '\n[chessdr0id] All requested builds finished\n'
