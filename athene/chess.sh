#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

DEVICE=athene
DEVICE_NAME="Motorola Moto G4 / G4 Plus"
MODELS="athene"
ARCH=armv7
API=24
MIN_SDK=24
MAX_SDK=25
SCREEN_WIDTH=1080
SCREEN_HEIGHT=1920
SCREEN_FPS=30
FRAME_FORMAT=jpg
VERSION=1.0
VERSION_CODE=1
CODENAME="Opening Move (O)"

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

chess_build "$@"
