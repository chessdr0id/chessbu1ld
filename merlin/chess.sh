#!/bin/sh
# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail

DEVICE=merlin
DEVICE_NAME="Motorola Moto G3 Turbo"
MODELS="merlin"
ARCH=armv7
API=27
MIN_SDK=26
MAX_SDK=27
SCREEN_WIDTH=720
SCREEN_HEIGHT=1280
SCREEN_FPS=30
FRAME_FORMAT=jpg
VERSION=2.0
VERSION_CODE=2
CODENAME="Gambit (G)"
# Experimental: LineageOS 15.1 for merlin is unofficial/experimental.
EXPERIMENTAL=1

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

chess_build "$@"
