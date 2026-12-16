#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

DEVICE=potter
DEVICE_NAME="Motorola Moto G5 Plus"
MODELS="potter"
ARCH=arm64
API=27
MIN_SDK=26
MAX_SDK=27
SCREEN_WIDTH=1080
SCREEN_HEIGHT=1920
SCREEN_FPS=30
FRAME_FORMAT=jpg
VERSION=2.0
VERSION_CODE=2
CODENAME="Gambit (G)"

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

chess_build "$@"
