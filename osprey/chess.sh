#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

DEVICE=osprey
DEVICE_NAME="Motorola Moto G3 (2015)"
MODELS="osprey"
ARCH=armv7
API=24
MIN_SDK=24
MAX_SDK=25
SCREEN_WIDTH=720
SCREEN_HEIGHT=1280
SCREEN_FPS=30
FRAME_FORMAT=jpg
VERSION=1.0
VERSION_CODE=1
CODENAME="Opening Move (O)"

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

chess_build "$@"
