#!/bin/bash

set -e

rm -rf ~/.wine-aoe ~/.local/share/aoe-ror
rm -f ~/.local/share/applications/aoe-ror.desktop \
      ~/.local/bin/aoe-ror \
      ~/.local/share/icons/hicolor/512x512/apps/aoe-ror.png \
      ~/.local/share/icons/aoe-ror.png

if command -v ufw >/dev/null 2>&1; then
    sudo ufw delete allow 2300:2400/udp 2>/dev/null || true
    sudo ufw delete allow 2300:2400/tcp 2>/dev/null || true
    sudo ufw delete allow 47624/tcp 2>/dev/null || true
    sudo ufw delete allow 47624/udp 2>/dev/null || true
    sudo ufw delete allow from 192.168.0.0/16 2>/dev/null || true
    sudo ufw reload 2>/dev/null || true
fi

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
fi
