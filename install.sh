#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GAME_ZIP_URL="https://github.com/pvhieu9702/aoe-ubuntu-24.04/raw/refs/heads/master/AOEFULL.zip"

WINE_VER="11.22"
WINE_URL="https://github.com/Kron4ek/Wine-Builds/releases/download/${WINE_VER}/wine-${WINE_VER}-amd64-wow64.tar.xz"
WINE_SHA="e2967393d203121195cba94159efe9b575a6fa8fad2815c557036e69285093d8"

RUNTIME_BASE="$HOME/.local/share/aoe-ror"
RUNTIME_DIR="$RUNTIME_BASE/wine-$WINE_VER"
WINE_BIN="$RUNTIME_DIR/bin/wine"
WINESERVER_BIN="$RUNTIME_DIR/bin/wineserver"

GAME_DIR_LOCAL="./game"
GAME_ZIP_DOWNLOAD="$GAME_DIR_LOCAL/AOEFULL.zip"
WINE_ARCHIVE="$RUNTIME_BASE/wine-${WINE_VER}.tar.xz"

WINE_PREFIX="$HOME/.wine-aoe"
GAME_DIR="$WINE_PREFIX/drive_c/Program Files"
GAME_ROOT="$GAME_DIR/AOEFULL"
LAUNCHER_BIN="$HOME/.local/bin/aoe-ror"
DESKTOP_FILE="$HOME/.local/share/applications/aoe-ror.desktop"

echo "=== Install runtime dependencies ==="

GNUTLS_PKG="libgnutls30"
if apt-cache show libgnutls30t64 >/dev/null 2>&1; then
    GNUTLS_PKG="libgnutls30t64"
fi

sudo apt update
sudo apt install -y \
    curl xz-utils unzip ca-certificates fonts-liberation \
    libx11-6 libxext6 libxrender1 libxrandr2 libxi6 libxcursor1 \
    libxcomposite1 libxinerama1 libfreetype6 libfontconfig1 \
    libgl1 libpulse0 "$GNUTLS_PKG"

echo "=== Install portable Wine $WINE_VER (WoW64) ==="

mkdir -p "$RUNTIME_BASE"

if [ ! -x "$WINE_BIN" ]; then
    if [ ! -f "$WINE_ARCHIVE" ] || ! echo "$WINE_SHA  $WINE_ARCHIVE" | sha256sum -c --status 2>/dev/null; then
        curl -fL --retry 3 --progress-bar "$WINE_URL" -o "$WINE_ARCHIVE.part"
        echo "$WINE_SHA  $WINE_ARCHIVE.part" | sha256sum -c --status || {
            echo "Wine archive sha256 mismatch!"
            rm -f "$WINE_ARCHIVE.part"
            exit 1
        }
        mv "$WINE_ARCHIVE.part" "$WINE_ARCHIVE"
    fi
    rm -rf "$RUNTIME_DIR.tmp"
    mkdir -p "$RUNTIME_DIR.tmp"
    tar -xJf "$WINE_ARCHIVE" -C "$RUNTIME_DIR.tmp" --strip-components=1
    rm -rf "$RUNTIME_DIR"
    mv "$RUNTIME_DIR.tmp" "$RUNTIME_DIR"
    rm -f "$WINE_ARCHIVE"
fi

echo "=== Wine version ==="
"$WINE_BIN" --version

echo "=== Create Wine prefix ==="

export WINEPREFIX="$WINE_PREFIX"

if [ ! -f "$WINE_PREFIX/system.reg" ]; then
    WINEDEBUG=-all "$WINE_BIN" wineboot --init >/dev/null 2>&1 || true
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true
fi

echo "=== Apply Wine prefix tweaks (fonts & crash dialog) ==="

TWEAKS_REG="$WINE_PREFIX/tweaks.reg"
{
    printf 'Windows Registry Editor Version 5.00\r\n\r\n'
    printf '[HKEY_CURRENT_USER\\Software\\Wine]\r\n"Version"="win7"\r\n\r\n'
    printf '[HKEY_CURRENT_USER\\Software\\Wine\\WineDbg]\r\n"ShowCrashDialog"=dword:00000000\r\n\r\n'
    printf '[HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements]\r\n'
    printf '"Arial"="Liberation Sans"\r\n"Times New Roman"="Liberation Serif"\r\n"Courier New"="Liberation Mono"\r\n'
    printf '"MS Sans Serif"="Liberation Sans"\r\n"Comic Sans MS"="Liberation Sans"\r\n\r\n'
} >"$TWEAKS_REG"
WINEDEBUG=-all "$WINE_BIN" regedit /S "Z:${TWEAKS_REG//\//\\}" >/dev/null 2>&1 || true
"$WINESERVER_BIN" -k 2>/dev/null || true
"$WINESERVER_BIN" -w 2>/dev/null || true
rm -f "$TWEAKS_REG"

for f in /usr/share/fonts/truetype/liberation/Liberation{Sans,Serif,Mono}-*.ttf; do
    if [ -f "$f" ]; then
        cp -n "$f" "$WINE_PREFIX/drive_c/windows/Fonts/" 2>/dev/null || true
    fi
done

echo "=== Extract game ==="

GAME_ZIP_SRC=""
CLEANUP_ZIP=0
if [ -f "$SCRIPT_DIR/AOEFULL.zip" ]; then
    GAME_ZIP_SRC="$SCRIPT_DIR/AOEFULL.zip"
else
    mkdir -p "$GAME_DIR_LOCAL"
    rm -f "$GAME_ZIP_DOWNLOAD"
    curl -L --fail --progress-bar "$GAME_ZIP_URL" -o "$GAME_ZIP_DOWNLOAD"
    GAME_ZIP_SRC="$GAME_ZIP_DOWNLOAD"
    CLEANUP_ZIP=1
fi

if [ ! -f "$GAME_ZIP_SRC" ]; then
    echo "Game zip not found: $GAME_ZIP_SRC"
    exit 1
fi

rm -rf "$GAME_ROOT"
mkdir -p "$GAME_ROOT"

unzip -q "$GAME_ZIP_SRC" -d "$GAME_DIR"
if [ "$CLEANUP_ZIP" = 1 ]; then
    rm -f "$GAME_ZIP_SRC"
fi

echo "=== Configure game registry ==="

GAME_REG="$WINE_PREFIX/game.reg"
{
    printf 'Windows Registry Editor Version 5.00\r\n\r\n'
    printf '[HKEY_LOCAL_MACHINE\\Software\\Microsoft\\Games\\Age of Empires\\1.00]\r\n'
    printf '"CDPath"="C:\\\\Program Files\\\\AOEFULL\\\\"\r\n'
    printf '"InstallationDirectory"="C:\\\\Program Files\\\\AOEFULL"\r\n'
    printf '"InstallType"="3"\r\n"Launched"="1"\r\n"PID"="00000-0000000-00000"\r\n"Version"="1.0b"\r\n"VersionType"="RetailVersion"\r\n\r\n'
    printf '[HKEY_LOCAL_MACHINE\\Software\\Microsoft\\Microsoft Games\\Age of Empires Expansion\\1.0]\r\n'
    printf '"EXE Path"="C:\\\\Program Files\\\\AOEFULL"\r\n'
    printf '"InstalledGroup"="3"\r\n"LangID"=dword:00000009\r\n"Launched"="1"\r\n'
    printf '"PID"="00000-0000000-00000"\r\n"Version"="1.0"\r\n"VersionType"="RetailVersion"\r\n\r\n'
    printf '[HKEY_CURRENT_USER\\Software\\Microsoft\\Games\\Age of Empires\\1.00]\r\n'
    printf '"Default Age Of Empires Multiplayer Service"="Internet TCP/IP Connection For DirectPlay"\r\n'
    printf '"Default Age Of Empires Player Name"="%s"\r\n\r\n' "${USER:-Player}"
} >"$GAME_REG"
WINEDEBUG=-all "$WINE_BIN" 'C:\windows\syswow64\regedit.exe' /S "Z:${GAME_REG//\//\\}" >/dev/null 2>&1 || true
"$WINESERVER_BIN" -k 2>/dev/null || true
"$WINESERVER_BIN" -w 2>/dev/null || true
rm -f "$GAME_REG"

echo "=== Install DirectPlay (from AOEFULL) ==="

DPLAY_TMP="$WINE_PREFIX/drive_c/dplay-tmp"
DPLAY_EXE=""
for cand in "$GAME_ROOT/Dplay60a.exe" "$GAME_ROOT/data/dplay60a.exe"; do
    if [ -f "$cand" ]; then
        DPLAY_EXE="$cand"
        break
    fi
done

if [ -n "$DPLAY_EXE" ]; then
    rm -rf "$DPLAY_TMP"
    mkdir -p "$DPLAY_TMP"
    (cd "$GAME_ROOT" && WINEDEBUG=-all "$WINE_BIN" "$DPLAY_EXE" /Q '/T:C:\dplay-tmp' /C >/dev/null 2>&1) || true
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true

    for f in dplayx.dll dpwsockx.dll dpmodemx.dll dplaysvr.exe; do
        src_f=$(find "$DPLAY_TMP" -maxdepth 1 -type f -iname "$f" -print -quit 2>/dev/null || true)
        if [ -n "$src_f" ]; then
            cp -f "$src_f" "$WINE_PREFIX/drive_c/windows/syswow64/$f"
        fi
    done
    rm -rf "$DPLAY_TMP"

    DPLAY_REG="$WINE_PREFIX/dplay.reg"
    {
        printf 'Windows Registry Editor Version 5.00\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine\\DllOverrides]\r\n'
        printf '"dplayx"="native,builtin"\r\n'
        printf '"dpwsockx"="native,builtin"\r\n'
        printf '"dpmodemx"="native,builtin"\r\n'
        printf '"dplaysvr.exe"="native,builtin"\r\n\r\n'
    } >"$DPLAY_REG"
    WINEDEBUG=-all "$WINE_BIN" regedit /S "Z:${DPLAY_REG//\//\\}" >/dev/null 2>&1 || true
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true
    rm -f "$DPLAY_REG"
fi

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

cat > "$LAUNCHER_BIN" << EOF
#!/bin/bash
set -euo pipefail

export WINEPREFIX="$WINE_PREFIX"
WINE_BIN="$WINE_BIN"
WINESERVER_BIN="$WINESERVER_BIN"
GAME_ROOT="$GAME_ROOT"
EOF

cat >> "$LAUNCHER_BIN" << 'EOF'

MODE="${1:-windowed}"

game_running() {
    pgrep -u "$(id -u)" -fi '^[a-z]:\\.*\\empiresxhd\.exe' >/dev/null 2>&1
}

screen_res() {
    local r=""
    if command -v xrandr >/dev/null 2>&1 && [ -n "${DISPLAY:-}" ]; then
        r=$(xrandr --current 2>/dev/null | awk '/\*/{print $1; exit}' || true)
    fi
    if [ -z "$r" ] && command -v xdpyinfo >/dev/null 2>&1 && [ -n "${DISPLAY:-}" ]; then
        r=$(xdpyinfo 2>/dev/null | awk '/dimensions:/{print $2; exit}' || true)
    fi
    case "$r" in
        [0-9]*x[0-9]*) echo "$r" ;;
        *) echo "1920x1080" ;;
    esac
}

set_decorated() {
    local val=$1
    local cur="Y"
    if grep -q '"Decorated"="N"' "$WINEPREFIX/user.reg" 2>/dev/null; then
        cur="N"
    fi
    [ "$cur" = "$val" ] && return 0

    local reg="$WINEPREFIX/decorated.reg"
    {
        printf 'Windows Registry Editor Version 5.00\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine\\X11 Driver]\r\n'
        printf '"Decorated"="%s"\r\n\r\n' "$val"
    } >"$reg"
    WINEDEBUG=-all "$WINE_BIN" regedit /S "Z:${reg//\//\\}" >/dev/null 2>&1 || true
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true
    rm -f "$reg"
}

# Clean up stale wineserver (e.g. leftover dplaysvr.exe) unless a game is already running
if command -v flock >/dev/null 2>&1; then
    exec 9>"$WINEPREFIX/.launch.lock"
    flock -w 30 9 || true
    if ! game_running; then
        "$WINESERVER_BIN" -k 2>/dev/null || true
        "$WINESERVER_BIN" -w 2>/dev/null || true
    fi
    exec 9>&-
elif ! game_running; then
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true
fi

if [ "$MODE" = "--borderless" ] || [ "$MODE" = "borderless" ]; then
    RES="${AOE_RES:-$(screen_res)}"
    set_decorated N
else
    S_RES=$(screen_res)
    SW=${S_RES%x*}
    SH=${S_RES#*x}
    if [ -n "${AOE_RES:-}" ]; then
        RES="$AOE_RES"
    elif [ "$SW" -ge 1320 ] 2>/dev/null && [ "$SH" -ge 1020 ] 2>/dev/null; then
        RES="1280x960"
    else
        RES="1024x768"
    fi
    set_decorated Y
fi

# Disable IME for raw English hotkeys in-game
export XMODIFIERS="@im=none"
unset GTK_IM_MODULE QT_IM_MODULE SDL_IM_MODULE CLUTTER_IM_MODULE

export WINEDEBUG="${AOE_WINEDEBUG:--all}"

cd "$GAME_ROOT"
rc=0
"$WINE_BIN" explorer "/desktop=AOE,$RES" Empiresxhd.exe NOSTARTUP || rc=$?

# Wait briefly for game process to exit, then clean up background processes (e.g. dplaysvr.exe)
for _ in 1 2 3 4 5 6 7 8 9 10; do
    game_running || break
    sleep 0.5
done
if ! game_running; then
    "$WINESERVER_BIN" -k 2>/dev/null || true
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
Actions=borderless;

[Desktop Action borderless]
Name=Play borderless fullscreen
Exec=$LAUNCHER_BIN --borderless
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
echo "$LAUNCHER_BIN                (windowed)"
echo "$LAUNCHER_BIN --borderless   (borderless fullscreen)"
