#!/bin/bash

set -e

rm -rf ~/.wine-aoe ~/.local/share/aoe-ror
rm -f ~/.local/share/applications/aoe-ror.desktop \
      ~/.local/bin/aoe-ror \
      ~/.local/share/icons/hicolor/512x512/apps/aoe-ror.png \
      ~/.local/share/icons/aoe-ror.png

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
fi
