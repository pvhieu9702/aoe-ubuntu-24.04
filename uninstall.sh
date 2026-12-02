#!/bin/bash

set -e

rm -rf ~/.wine-aoe ~/.local/share/aoe-ror
rm -f ~/.local/share/applications/aoe-ror.desktop ~/.local/bin/aoe-ror

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" || true
fi
