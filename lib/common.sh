#!/usr/bin/env bash

CHESS_ROOT="${CHESS_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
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
    : "${EXPERIMENTAL:=0}"

    case "${VERSION%%.*}" in
        ''|*[!0-9]*) chess_die "invalid VERSION: $VERSION" ;;
    esac
    [ "$MIN_SDK" -le "$MAX_SDK" ] || chess_die "MIN_SDK ($MIN_SDK) is greater than MAX_SDK ($MAX_SDK)"
    if [ "$API" -lt "$MIN_SDK" ] || [ "$API" -gt "$MAX_SDK" ]; then
        chess_die "API ($API) is outside the supported SDK range ($MIN_SDK-$MAX_SDK)"
    fi
    case "${VERSION%%.*}" in
        1)
            [ "$MIN_SDK" -ge 24 ] || chess_die "VERSION $VERSION requires MIN_SDK >= 24"
            [ "$MAX_SDK" -le 25 ] || chess_die "VERSION $VERSION requires MAX_SDK <= 25"
            ;;
        2)
            [ "$MIN_SDK" -ge 26 ] || chess_die "VERSION $VERSION requires MIN_SDK >= 26"
            [ "$MAX_SDK" -le 27 ] || chess_die "VERSION $VERSION requires MAX_SDK <= 27"
            ;;
        *)
            chess_die "unsupported VERSION major: $VERSION"
            ;;
    esac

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
    CHESS_GOOGLE_SANS="${CHESS_GOOGLE_SANS:-1}"
    CHESS_THEME="${CHESS_THEME:-0}"
    CHESS_KEYSTORE_PASS="${CHESS_KEYSTORE_PASS:-chessdr0id}"
    CHESS_KEY_ALIAS="${CHESS_KEY_ALIAS:-chessdr0id}"
    CHESS_APP="${CHESS_APP:-1}"
    CHESS_APP_SRC="${CHESS_APP_SRC:-$CHESS_ROOT/../android_packages_apps_ChessManager}"
    CHESS_APP_KEYSTORE="${CHESS_APP_KEYSTORE:-}"
    CHESS_APP_KEYSTORE_PASS="${CHESS_APP_KEYSTORE_PASS:-}"
    CHESS_APP_KEY_ALIAS="${CHESS_APP_KEY_ALIAS:-}"
    CHESS_APP_APK=""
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
            --no-app)
                CHESS_APP=0
                ;;
            --with-app)
                CHESS_APP=1
                ;;
            --app-src)
                [ $# -ge 2 ] || chess_die "--app-src requires a directory"
                CHESS_APP_SRC="$2"
                shift
                ;;
            --app-keystore)
                [ $# -ge 2 ] || chess_die "--app-keystore requires a .jks path"
                CHESS_APP_KEYSTORE="$2"
                shift
                ;;
            --app-key-alias)
                [ $# -ge 2 ] || chess_die "--app-key-alias requires an alias"
                CHESS_APP_KEY_ALIAS="$2"
                shift
                ;;
            --overlay)
                [ $# -ge 2 ] || chess_die "--overlay requires an APK path"
                CHESS_OVERLAYS+=("$2")
                shift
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
                printf '  --offline        Do not download missing dependencies\n'
                printf '  --no-fdroid      Do not bundle the F-Droid APK\n'
                printf '  --with-fdroid    Bundle F-Droid (default)\n'
                printf '  --app <apk>      Bundle an extra APK into /system/app (repeatable)\n'
                printf '  --no-app         Do not build/bundle ChessManager.apk\n'
                printf '  --with-app       Build/bundle ChessManager.apk (default)\n'
                printf '  --app-src <dir>  ChessManager source directory\n'
                printf '  --app-keystore <jks>  Keystore used to sign ChessManager.apk\n'
                printf '  --app-key-alias <alias> Key alias for ChessManager.apk\n'
                printf '  --overlay <apk>  Bundle an RRO overlay into /system/overlay (repeatable)\n'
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
        curl -fL -sS --retry 3 --connect-timeout 20 -A 'chessdr0id-builder/2.0' "$url" -o "$out"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$out" "$url"
    else
        return 1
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
        "$dest/system/chessdr0id" \
        "$dest/system/media"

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
        printf 'CHESSDROID_GOOGLE_SANS=%s\n' "$CHESS_GOOGLE_SANS"
        printf 'CHESSDROID_THEME=%s\n' "$CHESS_THEME"
        printf 'CHESSDROID_APP=%s\n' "$([ "$CHESS_APP" = "1" ] && echo 1 || echo 0)"
        printf 'CHESSDROID_APP_VERSION=%s\n' "${CHESS_APP_VERSION:-$VERSION}"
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

    chmod 0755 "$meta/update-binary"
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
        printf '  "app": %s,\n' "$([ "$CHESS_APP" = "1" ] && echo true || echo false)"
        printf '  "app_version": "%s",\n' "${CHESS_APP_VERSION:-$VERSION}"
        printf '  "app_sha256": "%s",\n' "$([ -n "${CHESS_APP_APK:-}" ] && sha256sum "$CHESS_APP_APK" | awk '{print $1}' || echo "")"
        printf '  "overlays": %s,\n' "${#CHESS_OVERLAYS[@]}"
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
        26) archive="platform-26_r02.zip" ;;
        27) archive="platform-27_r03.zip" ;;
        *) chess_die "android.jar is only configured for API 24-27 (got $API)" ;;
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
        -dname 'CN=chessdr0id, O=chessdr0id, C=BR' >/dev/null 2>&1 ||
        chess_die "failed to generate overlay keystore"
    chmod 0600 "$ks"

    printf '%s\n' "$ks"
}

chess_app_keystore() {
    local ks="${CHESS_APP_KEYSTORE:-}"
    local pass="${CHESS_APP_KEYSTORE_PASS:-}"
    local alias="${CHESS_APP_KEY_ALIAS:-}"
    local temp="${CHESS_TEMP_DIR:-$CHESS_ROOT/temp}"
    local reply

    if [ -z "$ks" ]; then
        if [ -t 0 ]; then
            printf 'Insert keystore for signing ChessManager.apk: (%s) ' \
                "temp/keystore/chessmanager.jks" >&2
            read -r ks
            [ -n "$ks" ] || ks="$temp/keystore/chessmanager.jks"
        else
            chess_die "ChessManager signing requires --app-keystore or CHESS_APP_KEYSTORE"
        fi
    fi

    if [ -z "$pass" ]; then
        if [ -t 0 ]; then
            printf 'Keystore password: ' >&2
            read -rs pass
            printf '\n' >&2
        else
            chess_die "ChessManager signing requires CHESS_APP_KEYSTORE_PASS"
        fi
    fi
    [ -n "$pass" ] || chess_die "empty keystore password"

    if [ ! -f "$ks" ]; then
        if [ -t 0 ]; then
            printf 'Keystore not found. Generate %s? [Y/n] ' "$ks" >&2
            read -r reply
            case "$reply" in
                n|N|no|NO) chess_die "keystore not found: $ks" ;;
            esac
        fi
        chess_require keytool
        mkdir -p "$(dirname -- "$ks")"
        keytool -genkeypair \
            -keystore "$ks" \
            -storepass "$pass" \
            -keypass "$pass" \
            -alias "${alias:-chessmanager}" \
            -keyalg RSA \
            -keysize 2048 \
            -validity 10000 \
            -dname 'CN=chessdr0id, O=chessdr0id, C=BR' >/dev/null 2>&1 ||
            chess_die "failed to generate ChessManager keystore"
        chmod 0600 "$ks"
        chess_log "Generated ChessManager keystore: $ks" >&2
    fi

    if [ -z "$alias" ] && command -v keytool >/dev/null 2>&1; then
        alias="$(keytool -list -keystore "$ks" -storepass "$pass" 2>/dev/null |
            awk -F, '/PrivateKeyEntry/ { gsub(/^[ \t]+|[ \t]+$/, "", $1); print $1; exit }')"
    fi
    [ -n "$alias" ] || alias="chessmanager"

    CHESS_APP_KEYSTORE="$ks"
    CHESS_APP_KEYSTORE_PASS="$pass"
    CHESS_APP_KEY_ALIAS="$alias"
    export CHESS_APP_KEYSTORE CHESS_APP_KEYSTORE_PASS CHESS_APP_KEY_ALIAS
    printf '%s\n' "$ks"
}

chess_build_app() {
    local src="${CHESS_APP_SRC:-$CHESS_ROOT/../android_packages_apps_ChessManager}"
    local jar ks work out gen sources
    local app_version="${CHESS_APP_VERSION:-$VERSION}"
    local app_code="${CHESS_APP_VERSION_CODE:-$VERSION_CODE}"
    local class_file
    local -a classes=()

    [ "$CHESS_APP" = "1" ] || return 0
    [ -d "$src" ] ||
        chess_die "ChessManager source not found: $src (clone android_packages_apps_ChessManager or set CHESS_APP_SRC)"
    [ -f "$src/AndroidManifest.xml" ] ||
        chess_die "ChessManager manifest not found in $src"
    src="$(cd -- "$src" && pwd)"

    chess_require aapt2
    chess_require javac
    chess_require d8
    chess_require apksigner
    chess_require zip
    chess_require keytool

    jar="$(chess_theme_android_jar)"
    chess_app_keystore >/dev/null
    ks="$CHESS_APP_KEYSTORE"
    work="$CHESS_TEMP_DIR/app"
    out="$CHESS_BUILD_DIR/ChessManager.apk"
    gen="$work/gen"
    sources="$work/sources.txt"

    rm -rf "$work"
    mkdir -p "$gen" "$work/classes" "$work/dex" "$CHESS_BUILD_DIR"

    chess_log "Building ChessManager ($app_version)..."
    aapt2 compile --dir "$src/res" -o "$work/res.zip" ||
        chess_die "ChessManager resource compilation failed"
    aapt2 link \
        -o "$work/unsigned.apk" \
        -I "$jar" \
        --manifest "$src/AndroidManifest.xml" \
        -R "$work/res.zip" \
        --java "$gen" \
        --min-sdk-version "$MIN_SDK" \
        --target-sdk-version "$API" \
        --version-code "$app_code" \
        --version-name "$app_version" \
        --auto-add-overlay ||
        chess_die "ChessManager resource linking failed"

    find "$src/src" "$gen" -name '*.java' > "$sources"
    javac -source 8 -target 8 -Xlint:-options \
        -classpath "$jar" \
        -d "$work/classes" @"$sources" ||
        chess_die "ChessManager Java compilation failed"

    while IFS= read -r class_file; do
        classes+=("$class_file")
    done < <(find "$work/classes" -name '*.class')
    [ "${#classes[@]}" -gt 0 ] || chess_die "ChessManager produced no classes"
    d8 --lib "$jar" --min-api "$MIN_SDK" --output "$work/dex" "${classes[@]}" ||
        chess_die "ChessManager dex compilation failed"

    ( cd "$work/dex" && zip -q "$work/unsigned.apk" classes.dex ) ||
        chess_die "failed to add classes.dex to ChessManager.apk"

    apksigner sign \
        --ks "$ks" \
        --ks-pass "pass:$CHESS_APP_KEYSTORE_PASS" \
        --key-pass "pass:$CHESS_APP_KEYSTORE_PASS" \
        --ks-key-alias "$CHESS_APP_KEY_ALIAS" \
        --min-sdk-version "$MIN_SDK" \
        --max-sdk-version "$MAX_SDK" \
        --v4-signing-enabled false \
        --out "$out" \
        "$work/unsigned.apk" >/dev/null ||
        chess_die "failed to sign ChessManager.apk"

    CHESS_APP_APK="$out"
    CHESS_APP_VERSION="$app_version"
    CHESS_APP_VERSION_CODE="$app_code"
    CHESS_EXTRA_APPS+=("$out")
    chess_log "ChessManager: $out"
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
            --min-sdk-version "$MIN_SDK" \
            --target-sdk-version "$API" \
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
    if [ -n "${CHESS_APP_APK:-}" ]; then
        printf '   ChessManager: %s\n' "$CHESS_APP_APK"
    else
        printf '   ChessManager: not included\n'
    fi
    if [ "${#CHESS_EXTRA_APPS[@]}" -gt 0 ]; then
        printf '   Extra apps: %s\n' "${#CHESS_EXTRA_APPS[@]}"
    fi
    if [ "${#CHESS_OVERLAYS[@]}" -gt 0 ]; then
        printf '   Overlays: %s\n' "${#CHESS_OVERLAYS[@]}"
    fi
    printf '   Google Sans font: %s\n' "$([ "$CHESS_GOOGLE_SANS" = "1" ] && echo included || echo stock)"
    printf '   Theme overlays: %s\n' "$([ "$CHESS_THEME" = "1" ] && echo included || echo disabled)"
    printf '   Wallpaper: bundled (asks in recovery)\n'
    printf '   Manifest: %s\n' "$CHESS_MANIFEST"
    if [ "${AB_DEVICE:-0}" = "1" ]; then
        printf '   Note: A/B device; use a recovery that mounts logical system partitions.\n'
    fi
    if [ "${EXPERIMENTAL:-0}" = "1" ]; then
        printf '   Note: experimental profile; use an unofficial/experimental Android 8.x ROM.\n'
    fi
    printf '======================================\n'
}

chess_build() {
    chess_parse_flags "$@"
    chess_init

    if [ "${EXPERIMENTAL:-0}" = "1" ]; then
        chess_warn "$DEVICE is an experimental profile; use an unofficial/experimental Android 8.x ROM"
    fi

    if [ "$CHESS_NO_UNINSTALL" = "1" ]; then
        rm -f "$CHESS_UNINSTALL" "$CHESS_UNINSTALL.sha256"
    fi
    if [ "$CHESS_NO_BOOTANIM" = "1" ]; then
        rm -f \
            "$CHESS_BOOTANIM_COPY" \
            "$CHESS_BOOTANIM_COPY.sha256" \
            "$CHESS_BOOTANIM_PREVIEW"
    fi
    if [ "$CHESS_APP" != "1" ]; then
        rm -f "$CHESS_BUILD_DIR/ChessManager.apk"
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

    if [ "$CHESS_THEME" = "1" ]; then
        chess_build_overlays
    fi

    chess_build_app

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
