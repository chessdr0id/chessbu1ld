#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

DEVICE=bangkk
DEVICE_NAME="Motorola Moto G84 5G"
MODELS="bangkk"
ARCH=arm64
API=33
SCREEN_WIDTH=1080
SCREEN_HEIGHT=2400
SCREEN_FPS=30
FRAME_FORMAT=jpg
AB_DEVICE=1
VERSION=1.0
VERSION_CODE=1

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

chess_build "$@"
