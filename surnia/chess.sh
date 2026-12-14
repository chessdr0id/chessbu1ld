#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

DEVICE=surnia
DEVICE_NAME="Motorola Moto E (2015)"
MODELS="surnia"
ARCH=armv7
API=24
MIN_SDK=24
MAX_SDK=25
SCREEN_WIDTH=540
SCREEN_HEIGHT=960
SCREEN_FPS=30
FRAME_FORMAT=jpg
VERSION=1.0
VERSION_CODE=1
CODENAME="Opening Move (O)"

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

chess_build "$@"
