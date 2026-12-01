#!/bin/bash

set -euo pipefail

GAME_ZIP_URL="https://github.com/pvhieu9702/aoe-ubuntu-24.04/raw/refs/heads/master/AOEFULL.zip"
DDRAW_VER="7.1.0.0"
DDRAW_URL="https://github.com/FunkyFr3sh/cnc-ddraw/releases/download/v${DDRAW_VER}/cnc-ddraw.zip"
DDRAW_SHA="0b13ab89a64c9918189b1dadd449ef6ed3cb3b7b19cabd96d8adbd95505bb908"

GAME_DIR_LOCAL="./game"
GAME_ZIP="$GAME_DIR_LOCAL/AOEFULL.zip"
DDRAW_ZIP="$GAME_DIR_LOCAL/cnc-ddraw-${DDRAW_VER}.zip"

WINE_PREFIX="$HOME/.wine-aoe"
GAME_DIR="$WINE_PREFIX/drive_c/Program Files"
GAME_ROOT="$GAME_DIR/AOEFULL"
LAUNCHER_BIN="$HOME/.local/bin/aoe-ror"
DESKTOP_FILE="$HOME/.local/share/applications/aoe-ror.desktop"

UBUNTU_CODENAME="$(. /etc/os-release && echo "$VERSION_CODENAME")"
WINEHQ_SOURCE="/etc/apt/sources.list.d/winehq-${UBUNTU_CODENAME}.sources"

ini_set() {
    local f=$1 k=$2 v=$3
    v=${v//\\/\\\\}
    awk -v k="$k" -v v="$v" 'BEGIN{s=0;done=0}
        /^\[/{ if(s && !done){print k"="v"\r"; done=1} s=($0 ~ /^\[ddraw\]/) }
        s && !done && $0 ~ "^"k"=" { print k"="v"\r"; done=1; next }
        {print}
        END{ if(s && !done) print k"="v"\r" }' "$f" >"$f.new" && mv "$f.new" "$f"
}

echo "=== Install dependencies ==="

sudo dpkg --add-architecture i386 || true
sudo mkdir -pm755 /etc/apt/keyrings

if [ ! -f /etc/apt/keyrings/winehq-archive.key ]; then
    sudo wget -O /etc/apt/keyrings/winehq-archive.key \
    https://dl.winehq.org/wine-builds/winehq.key
fi

if [ ! -f "$WINEHQ_SOURCE" ]; then
    sudo wget -O "$WINEHQ_SOURCE" \
    "https://dl.winehq.org/wine-builds/ubuntu/dists/${UBUNTU_CODENAME}/winehq-${UBUNTU_CODENAME}.sources"
fi

sudo apt update
sudo apt install -y --install-recommends winehq-stable winetricks unzip curl fonts-liberation

echo "=== Wine version ==="
wine --version

echo "=== Create Wine 32-bit prefix ==="

export WINEARCH=win32
export WINEPREFIX="$WINE_PREFIX"

if [ ! -d "$WINE_PREFIX" ]; then
    wineboot --init
fi

echo "=== Apply Wine prefix tweaks (fonts & crash dialog) ==="

TWEAKS_REG="$WINE_PREFIX/tweaks.reg"
{
    printf 'Windows Registry Editor Version 5.00\r\n\r\n'
    printf '[HKEY_CURRENT_USER\\Software\\Wine\\WineDbg]\r\n"ShowCrashDialog"=dword:00000000\r\n\r\n'
    printf '[HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements]\r\n'
    printf '"Arial"="Liberation Sans"\r\n"Times New Roman"="Liberation Serif"\r\n"Courier New"="Liberation Mono"\r\n'
    printf '"MS Sans Serif"="Liberation Sans"\r\n"Comic Sans MS"="Liberation Sans"\r\n\r\n'
} >"$TWEAKS_REG"
WINEDEBUG=-all wine regedit /S "Z:${TWEAKS_REG//\//\\}" >/dev/null 2>&1 || true
wineserver -w 2>/dev/null || true
rm -f "$TWEAKS_REG"

for f in /usr/share/fonts/truetype/liberation/Liberation{Sans,Serif,Mono}-*.ttf; do
    [ -f "$f" ] && cp -n "$f" "$WINE_PREFIX/drive_c/windows/Fonts/" 2>/dev/null || true
done

echo "=== Install DirectPlay ==="

WINEPREFIX="$WINE_PREFIX" winetricks -q directplay

echo "=== Download game zip ==="

mkdir -p "$GAME_DIR_LOCAL"

if [ -f "$GAME_ZIP" ]; then
    rm -f "$GAME_ZIP"
fi
curl -L --fail --progress-bar "$GAME_ZIP_URL" -o "$GAME_ZIP"

echo "=== Extract game ==="

if [ ! -f "$GAME_ZIP" ]; then
    echo "Game zip not found: $GAME_ZIP"
    exit 1
fi

rm -rf "$GAME_ROOT"
mkdir -p "$GAME_ROOT"

unzip -q "$GAME_ZIP" -d "$GAME_DIR"
rm -f "$GAME_ZIP"

echo "=== Install and optimize cnc-ddraw ==="

if [ ! -f "$DDRAW_ZIP" ] || ! echo "$DDRAW_SHA  $DDRAW_ZIP" | sha256sum -c --status 2>/dev/null; then
    curl -L --fail --progress-bar "$DDRAW_URL" -o "$DDRAW_ZIP"
    echo "$DDRAW_SHA  $DDRAW_ZIP" | sha256sum -c --status || {
        echo "cnc-ddraw sha256 mismatch!"
        rm -f "$DDRAW_ZIP"
        exit 1
    }
fi

if [ -f "$GAME_ROOT/ddraw.dll" ] && [ ! -f "$GAME_ROOT/ddraw.dll.orig" ]; then
    mv "$GAME_ROOT/ddraw.dll" "$GAME_ROOT/ddraw.dll.orig"
fi
if [ -f "$GAME_ROOT/ddraw.ini" ] && [ ! -f "$GAME_ROOT/ddraw.ini.orig" ]; then
    mv "$GAME_ROOT/ddraw.ini" "$GAME_ROOT/ddraw.ini.orig"
fi

unzip -q -o "$DDRAW_ZIP" ddraw.dll ddraw.ini 'Shaders/*' 'cnc-ddraw config.exe' -d "$GAME_ROOT"
rm -f "$DDRAW_ZIP"

DDRAW_INI="$GAME_ROOT/ddraw.ini"
ini_set "$DDRAW_INI" windowed true
ini_set "$DDRAW_INI" fullscreen true
ini_set "$DDRAW_INI" maintas true
ini_set "$DDRAW_INI" adjmouse true
ini_set "$DDRAW_INI" singlecpu false
ini_set "$DDRAW_INI" renderer opengl
ini_set "$DDRAW_INI" shader 'Shaders\interpolation\bilinear.glsl'
ini_set "$DDRAW_INI" vsync false

echo "=== Configure firewall ==="

if command -v ufw >/dev/null 2>&1; then
    sudo ufw allow 2300:2400/udp
    sudo ufw allow 2300:2400/tcp
    sudo ufw allow 47624/tcp
    sudo ufw allow 47624/udp
    sudo ufw allow from 192.168.0.0/16
    sudo ufw reload || true
fi

echo "=== Create launcher script ==="

mkdir -p "$(dirname "$LAUNCHER_BIN")"

cat > "$LAUNCHER_BIN" << 'EOF'
#!/bin/bash
set -euo pipefail

export WINEPREFIX="$HOME/.wine-aoe"
GAME_ROOT="$WINEPREFIX/drive_c/Program Files/AOEFULL"
DDRAW_INI="$GAME_ROOT/ddraw.ini"

MODE="${1:-fullscreen}"

ini_set() {
    local f=$1 k=$2 v=$3
    v=${v//\\/\\\\}
    awk -v k="$k" -v v="$v" 'BEGIN{s=0;done=0}
        /^\[/{ if(s && !done){print k"="v"\r"; done=1} s=($0 ~ /^\[ddraw\]/) }
        s && !done && $0 ~ "^"k"=" { print k"="v"\r"; done=1; next }
        {print}
        END{ if(s && !done) print k"="v"\r" }' "$f" >"$f.new" && mv "$f.new" "$f"
}

software_gl() {
    [ "${LIBGL_ALWAYS_SOFTWARE:-}" = 1 ] && return 0
    if command -v glxinfo >/dev/null 2>&1 && [ -n "${DISPLAY:-}" ]; then
        local r
        r=$(glxinfo -B 2>/dev/null | sed -n 's/.*renderer string: //p')
        if [ -n "$r" ]; then
            case "$r" in *llvmpipe*|*softpipe*|*[Ss]oftware*|*SWR*) return 0 ;; *) return 1 ;; esac
        fi
    fi
    if compgen -G '/dev/dri/renderD*' >/dev/null || [ -e /dev/nvidia0 ]; then
        return 1
    fi
    return 0
}

game_running() {
    pgrep -u "$(id -u)" -fi '^[a-z]:\\.*\\empiresxhd\.exe' >/dev/null 2>&1
}

if [ -f "$DDRAW_INI" ]; then
    if [ "$MODE" = "--windowed" ] || [ "$MODE" = "windowed" ]; then
        ini_set "$DDRAW_INI" fullscreen false
    else
        ini_set "$DDRAW_INI" fullscreen true
    fi
    ini_set "$DDRAW_INI" windowed true
    ini_set "$DDRAW_INI" singlecpu false
    if software_gl; then
        ini_set "$DDRAW_INI" renderer gdi
    else
        ini_set "$DDRAW_INI" renderer opengl
    fi
fi

# Clean up stale wineserver (e.g. leftover dplaysvr.exe) unless a game is already running
if command -v flock >/dev/null 2>&1; then
    exec 9>"$WINEPREFIX/.launch.lock"
    flock -w 30 9 || true
    if ! game_running; then
        wineserver -k 2>/dev/null || true
        wineserver -w 2>/dev/null || true
    fi
    exec 9>&-
elif ! game_running; then
    wineserver -k 2>/dev/null || true
    wineserver -w 2>/dev/null || true
fi

# Disable IME for raw English hotkeys in-game
export XMODIFIERS="@im=none"
unset GTK_IM_MODULE QT_IM_MODULE SDL_IM_MODULE CLUTTER_IM_MODULE

export WINEDEBUG="${AOE_WINEDEBUG:--all}"
export WINEDLLOVERRIDES="mscoree,mshtml=;ddraw=n,b"

cd "$GAME_ROOT"
rc=0
wine Empiresxhd.exe NOSTARTUP || rc=$?

# Wait briefly for game process to exit, then clean up dplaysvr.exe
for _ in 1 2 3 4 5 6 7 8 9 10; do
    game_running || break
    sleep 0.5
done
if ! game_running; then
    wineserver -k 2>/dev/null || true
fi

exit "$rc"
EOF

chmod +x "$LAUNCHER_BIN"

echo "=== Create desktop launcher ==="

mkdir -p "$HOME/.local/share/applications"

cat > "$DESKTOP_FILE" << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Age of Empires - Rise of Rome
Comment=Age of Empires Rise of Rome
Exec=$LAUNCHER_BIN
Icon=applications-games
Terminal=false
Categories=Game;
StartupNotify=true
Actions=windowed;display;

[Desktop Action windowed]
Name=Play in a window
Exec=$LAUNCHER_BIN --windowed

[Desktop Action display]
Name=Display settings (cnc-ddraw)
Exec=bash -c 'export WINEPREFIX="\$HOME/.wine-aoe" WINEDEBUG=-all && cd "\$HOME/.wine-aoe/drive_c/Program Files/AOEFULL" && wine "cnc-ddraw config.exe"'
EOF

chmod +x "$DESKTOP_FILE"

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" || true
fi

echo "=== Done ==="
echo "Run game from application menu:"
echo "Age of Empires - Rise of Rome"
echo
echo "Or manually:"
echo "$LAUNCHER_BIN"
echo "$LAUNCHER_BIN --windowed"