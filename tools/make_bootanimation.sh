#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

usage() {
    printf 'Usage: %s [options]\n' "$(basename "$0")"
    printf '  --logo PATH           Source logo image (required)\n'
    printf '  --width N             Screen width (default: 720)\n'
    printf '  --height N            Screen height (default: 1280)\n'
    printf '  --fps N               Frames per second (default: 30)\n'
    printf '  --format png|jpg      Frame format (default: png)\n'
    printf '  --device NAME         Device codename\n'
    printf '  --device-name NAME    Human readable device name\n'
    printf '  --intro-frames N      Intro frame count (default: 18)\n'
    printf '  --loop-frames N       Loop frame count (default: 30)\n'
    printf '  --out PATH            Output zip path\n'
    printf '  --preview PATH        Optional animated GIF preview\n'
    printf '  -h, --help            Show this help\n'
}

LOGO=""
WIDTH=720
HEIGHT=1280
FPS=30
FORMAT=png
DEVICE=""
DEVICE_NAME=""
INTRO_FRAMES=18
LOOP_FRAMES=30
OUT=""
PREVIEW=""

while (($#)); do
    case "$1" in
        --logo) LOGO="$2"; shift 2 ;;
        --width) WIDTH="$2"; shift 2 ;;
        --height) HEIGHT="$2"; shift 2 ;;
        --fps) FPS="$2"; shift 2 ;;
        --format) FORMAT="$2"; shift 2 ;;
        --device) DEVICE="$2"; shift 2 ;;
        --device-name) DEVICE_NAME="$2"; shift 2 ;;
        --intro-frames) INTRO_FRAMES="$2"; shift 2 ;;
        --loop-frames) LOOP_FRAMES="$2"; shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        --preview) PREVIEW="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
done

[ -n "$LOGO" ] || { printf 'Missing --logo\n' >&2; exit 2; }
[ -f "$LOGO" ] || { printf 'Logo not found: %s\n' "$LOGO" >&2; exit 2; }
[ -n "$OUT" ] || { printf 'Missing --out\n' >&2; exit 2; }
case "$FORMAT" in png|jpg|jpeg) ;; *) printf 'Unsupported format: %s\n' "$FORMAT" >&2; exit 2 ;; esac
if [ "$FORMAT" = "jpeg" ]; then
    FORMAT=jpg
fi

command -v zip >/dev/null 2>&1 || { printf 'zip is required\n' >&2; exit 1; }

if command -v magick >/dev/null 2>&1; then
    MAGICK=magick
elif command -v convert >/dev/null 2>&1; then
    MAGICK=convert
else
    printf 'ImageMagick is required\n' >&2
    exit 1
fi

mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"

TMPBASE="${TMPDIR:-}"
if [ -z "$TMPBASE" ] || [ ! -d "$TMPBASE" ] || [ ! -w "$TMPBASE" ]; then
    TMPBASE="$(dirname "$OUT")"
fi
mkdir -p "$TMPBASE"
WORK="$(mktemp -d "$TMPBASE/chessboot.XXXXXX" 2>/dev/null || true)"
if [ -z "$WORK" ]; then
    WORK="$TMPBASE/chessboot.$$"
    mkdir -p "$WORK"
fi
trap 'rm -rf "$WORK"' EXIT

SMALL="$WIDTH"
if [ "$HEIGHT" -lt "$SMALL" ]; then
    SMALL="$HEIGHT"
fi
SIZE=$((SMALL * 42 / 100))
CENTER=$((SIZE / 2 + 1))
LOGO_OFFSET=$((HEIGHT * 9 / 100))
TEXT_OFFSET=$((HEIGHT * 10 / 100))
POINTSIZE=$((WIDTH / 16))
KERNING=$((POINTSIZE / 5))
RING_PAD=$((SIZE / 12))
RING_SIZE=$((SIZE + RING_PAD * 2))
RING_CENTER=$((RING_SIZE / 2))
RING_RADIUS=$((SIZE / 2 + RING_PAD / 2))

printf '[bootanimation] %s%s (%sx%s), %s frames intro + %s frames loop\n' \
    "${DEVICE:+$DEVICE }" "${DEVICE_NAME:-bootanimation}" "$WIDTH" "$HEIGHT" "$INTRO_FRAMES" "$LOOP_FRAMES"

"$MAGICK" -size "${WIDTH}x${HEIGHT}" gradient:'#06090d-#0e1822' \
    \( -size "${WIDTH}x${HEIGHT}" pattern:checkerboard -colorspace Gray -auto-level -evaluate multiply 0.07 \) \
    -compose Overlay -composite \
    \( -size "${WIDTH}x${HEIGHT}" radial-gradient:'#ffffff-#303030' \) \
    -compose Multiply -composite \
    "$WORK/bg.png"

"$MAGICK" "$LOGO" -resize "${SIZE}x${SIZE}^" -gravity center -extent "${SIZE}x${SIZE}" \
    \( -size "${SIZE}x${SIZE}" xc:black -fill white -draw "circle $CENTER,$CENTER $CENTER,1" \) \
    -alpha off -compose CopyOpacity -composite \
    "$WORK/logo.png"

GLOW_SIZE=$((SIZE + SIZE / 2))
GLOW_CENTER=$((GLOW_SIZE / 2))
"$MAGICK" -size "${GLOW_SIZE}x${GLOW_SIZE}" xc:none -fill white \
    -draw "circle $GLOW_CENTER,$GLOW_CENTER $GLOW_CENTER,$((GLOW_CENTER - SIZE / 2))" \
    -blur 0x$((SIZE / 10)) \
    -channel RGB -fill '#3fb950' -colorize 100 \
    "$WORK/glow.png"

FONT_ARGS=()
if "$MAGICK" -list font 2>/dev/null | grep -q 'Font: DejaVu-Sans-Bold'; then
    FONT_ARGS=(-font DejaVu-Sans-Bold)
fi

"$MAGICK" -background none -fill '#e6edf3' "${FONT_ARGS[@]}" \
    -pointsize "$POINTSIZE" -kerning "$KERNING" label:'chessdr0id' \
    "$WORK/title.png"

render_frame() {
    local part="$1"
    local index="$2"
    local scale="$3"
    local alpha="$4"
    local glow_scale="$5"
    local ring_file="$6"
    local ring_alpha="$7"
    local text_alpha="$8"
    local name

    name="$(printf '%05d' "$index")"

    local -a cmd=("$MAGICK" "$WORK/bg.png")
    cmd+=(-gravity center)

    if [ -n "$ring_file" ] && [ "$ring_alpha" != "0" ]; then
        cmd+=(
            \( "$ring_file" -channel A -evaluate Multiply "$ring_alpha" +channel \)
            -geometry "+0-$LOGO_OFFSET" -compose Over -composite
        )
    fi

    cmd+=(
        \( "$WORK/glow.png" -resize "${glow_scale}%" -channel A -evaluate Multiply "$alpha" +channel \)
        -geometry "+0-$LOGO_OFFSET" -compose Screen -composite
        \( "$WORK/logo.png" -resize "${scale}%" -channel A -evaluate Multiply "$alpha" +channel \)
        -geometry "+0-$LOGO_OFFSET" -compose Over -composite
    )

    if [ "$text_alpha" != "0" ]; then
        cmd+=(
            \( "$WORK/title.png" -channel A -evaluate Multiply "$text_alpha" +channel \)
            -geometry "+0+$TEXT_OFFSET" -compose Over -composite
        )
    fi

    cmd+=(-background '#06090d' -alpha remove -alpha off -strip)

    if [ "$FORMAT" = "png" ]; then
        cmd+=(-colors 128 "PNG8:$part/$name.png")
    else
        cmd+=(-quality 90 "$part/$name.jpg")
    fi

    "${cmd[@]}"
}

make_ring() {
    local start="$1"
    local end="$2"
    local out="$3"
    "$MAGICK" -size "${RING_SIZE}x${RING_SIZE}" xc:none -fill none \
        -stroke '#154d25' -strokewidth 4 \
        -draw "circle $RING_CENTER,$RING_CENTER $RING_CENTER,$((RING_CENTER - RING_RADIUS))" \
        -stroke '#3fb950' -strokewidth 5 \
        -draw "stroke-linecap round arc $((RING_CENTER - RING_RADIUS)),$((RING_CENTER - RING_RADIUS)) $((RING_CENTER + RING_RADIUS)),$((RING_CENTER + RING_RADIUS)) $start,$end" \
        "$out"
}

mkdir -p "$WORK/part0" "$WORK/part1"
make_ring 0 100 "$WORK/ring_intro.png"

for ((i = 0; i < INTRO_FRAMES; i++)); do
    if [ "$INTRO_FRAMES" -gt 1 ]; then
        t="$(awk -v i="$i" -v n="$INTRO_FRAMES" 'BEGIN { printf "%.4f", i / (n - 1) }')"
    else
        t=1
    fi
    ease="$(awk -v t="$t" 'BEGIN { printf "%.4f", 1 - (1 - t) * (1 - t) * (1 - t) }')"
    scale="$(awk -v e="$ease" 'BEGIN { printf "%.2f", 55 + 45 * e }')"
    alpha="$(awk -v t="$t" 'BEGIN { printf "%.3f", t * t }')"
    glow_scale="$(awk -v e="$ease" 'BEGIN { printf "%.2f", 118 + 8 * e }')"
    ring_alpha="$(awk -v t="$t" 'BEGIN { if (t < 0.7) printf "0"; else printf "%.3f", (t - 0.7) / 0.3 }')"
    render_frame "$WORK/part0" "$i" "$scale" "$alpha" "$glow_scale" "$WORK/ring_intro.png" "$ring_alpha" "$alpha"
done

for ((i = 0; i < LOOP_FRAMES; i++)); do
    scale="$(awk -v i="$i" -v n="$LOOP_FRAMES" 'BEGIN { printf "%.2f", 100 + 2.8 * sin(2 * 3.14159265 * i / n) }')"
    glow_scale="$(awk -v i="$i" -v n="$LOOP_FRAMES" 'BEGIN { printf "%.2f", 114 + 6 * sin(2 * 3.14159265 * i / n) }')"
    start="$(awk -v i="$i" -v n="$LOOP_FRAMES" 'BEGIN { printf "%d", i * 360 / n }')"
    end=$((start + 100))

    make_ring "$start" "$end" "$WORK/ring.png"

    render_frame "$WORK/part1" "$i" "$scale" 1 "$glow_scale" "$WORK/ring.png" 1 1
done

printf '%s %s %s\np 1 0 part0\np 0 0 part1\n' "$WIDTH" "$HEIGHT" "$FPS" > "$WORK/desc.txt"

rm -f "$OUT"
( cd "$WORK" && zip -qr -X -0 "$OUT" desc.txt part0 part1 )

printf '[bootanimation] %s (%s)\n' "$OUT" "$(du -h "$OUT" | awk '{print $1}')"

if [ -n "$PREVIEW" ]; then
    mkdir -p "$(dirname "$PREVIEW")"
    PREVIEW="$(cd "$(dirname "$PREVIEW")" && pwd)/$(basename "$PREVIEW")"
    printf '[bootanimation] Generating GIF preview...\n'
    "$MAGICK" -delay 3 -loop 0 "$WORK"/part0/*."$FORMAT" "$WORK"/part1/*."$FORMAT" \
        -resize 360x -layers Optimize "$PREVIEW"
    printf '[bootanimation] %s (%s)\n' "$PREVIEW" "$(du -h "$PREVIEW" | awk '{print $1}')"
fi
