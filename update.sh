#!/bin/bash

set -euo pipefail

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
INSTALL_URL="https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/install.sh"

if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/install.sh" ]; then
    exec bash "$SCRIPT_DIR/install.sh" --update "$@"
fi

TMP_INSTALL=$(mktemp)
trap 'rm -f "$TMP_INSTALL"' EXIT
curl -fsSL "$INSTALL_URL" -o "$TMP_INSTALL"
exec bash "$TMP_INSTALL" --update "$@"
