#!/usr/bin/env bash

set -euo pipefail

echo "Select a device, select help for a device list"
read -rp "Device: " device

case "$device" in
	bangkk)
	 chess_target=bangkk
	  ;;

	harpia)
	 chess_target=harpia
	  ;;
	help)
	  echo "List of devices:"
	  echo "motorola-bangkk"
	  echo "motorola-harpia"
	  ;;
esac

bash "${chess_target}/chess.sh"

