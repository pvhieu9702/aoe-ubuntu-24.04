#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GAME_ZIP_URL="https://github.com/pvhieu9702/aoe-ubuntu-24.04/raw/refs/heads/master/AOEFULL.zip"
ICON_URL="https://github.com/pvhieu9702/aoe-ubuntu-24.04/raw/refs/heads/master/icon.png"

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
ICON_DIR="$HOME/.local/share/icons/hicolor/512x512/apps"
ICON_FILE="$ICON_DIR/aoe-ror.png"
DESKTOP_FILE="$HOME/.local/share/applications/aoe-ror.desktop"

export WINEPREFIX="$WINE_PREFIX"

UPDATE_ONLY=0
DO_FIREWALL=0
SET_PLAYER_NAME=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  --update, --config-only   Update registry tweaks, launcher, and desktop entry only
                            (skip apt, Wine download, and game re-extraction)
  --firewall                (With --update) also re-apply ufw firewall rules
  --name <player_name>      Set multiplayer player name in game registry
  -h, --help                Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --update|--config-only) UPDATE_ONLY=1 ;;
        --firewall) DO_FIREWALL=1 ;;
        --name) SET_PLAYER_NAME="${2:?missing value for --name}"; shift ;;
        --name=*) SET_PLAYER_NAME="${1#--name=}" ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

stop_wineserver() {
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true
}

install_deps() {
    echo "=== Install runtime dependencies ==="
    local gnutls_pkg="libgnutls30"
    if apt-cache show libgnutls30t64 >/dev/null 2>&1; then
        gnutls_pkg="libgnutls30t64"
    fi

    sudo apt update
    sudo apt install -y \
        curl xz-utils unzip ca-certificates fonts-liberation \
        libx11-6 libxext6 libxrender1 libxrandr2 libxi6 libxcursor1 \
        libxcomposite1 libxinerama1 libfreetype6 libfontconfig1 \
        libgl1 libpulse0 "$gnutls_pkg"
}

install_wine() {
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
}

init_prefix() {
    echo "=== Create Wine prefix ==="
    if [ ! -f "$WINE_PREFIX/system.reg" ]; then
        WINEDEBUG=-all "$WINE_BIN" wineboot --init >/dev/null 2>&1 || true
        stop_wineserver
    fi
}

apply_prefix_tweaks() {
    echo "=== Apply Wine prefix tweaks (fonts, crash dialog & mouse grab) ==="
    local tweaks_reg="$WINE_PREFIX/tweaks.reg"
    {
        printf 'Windows Registry Editor Version 5.00\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine]\r\n"Version"="win7"\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine\\WineDbg]\r\n"ShowCrashDialog"=dword:00000000\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine\\X11 Driver]\r\n"GrabFullscreen"="Y"\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements]\r\n'
        printf '"Arial"="Liberation Sans"\r\n"Times New Roman"="Liberation Serif"\r\n"Courier New"="Liberation Mono"\r\n'
        printf '"MS Sans Serif"="Liberation Sans"\r\n"Comic Sans MS"="Liberation Sans"\r\n\r\n'
    } >"$tweaks_reg"
    WINEDEBUG=-all "$WINE_BIN" regedit /S "Z:${tweaks_reg//\//\\}" >/dev/null 2>&1 || true
    stop_wineserver
    rm -f "$tweaks_reg"

    local f
    for f in /usr/share/fonts/truetype/liberation/Liberation{Sans,Serif,Mono}-*.ttf; do
        if [ -f "$f" ]; then
            cp -n "$f" "$WINE_PREFIX/drive_c/windows/Fonts/" 2>/dev/null || true
        fi
    done
}

extract_game() {
    echo "=== Extract game ==="
    local game_zip_src="" cleanup_zip=0
    if [ -f "$SCRIPT_DIR/AOEFULL.zip" ]; then
        game_zip_src="$SCRIPT_DIR/AOEFULL.zip"
    else
        mkdir -p "$GAME_DIR_LOCAL"
        rm -f "$GAME_ZIP_DOWNLOAD"
        curl -L --fail --progress-bar "$GAME_ZIP_URL" -o "$GAME_ZIP_DOWNLOAD"
        game_zip_src="$GAME_ZIP_DOWNLOAD"
        cleanup_zip=1
    fi

    if [ ! -f "$game_zip_src" ]; then
        echo "Game zip not found: $game_zip_src"
        exit 1
    fi

    rm -rf "$GAME_ROOT"
    mkdir -p "$GAME_ROOT"

    unzip -q "$game_zip_src" -d "$GAME_DIR"
    if [ "$cleanup_zip" = 1 ]; then
        rm -f "$game_zip_src"
    fi
}

configure_game_registry() {
    echo "=== Configure game registry ==="
    local pname="$SET_PLAYER_NAME"
    if [ -z "$pname" ] && [ -f "$WINE_PREFIX/user.reg" ]; then
        pname=$(sed -n 's/^"Default Age Of Empires Player Name"="\(.*\)"\r\{0,1\}$/\1/p' "$WINE_PREFIX/user.reg" | head -1 || true)
    fi
    [ -n "$pname" ] || pname="${USER:-Player}"
    pname=${pname//[\"\\]/}
    pname=${pname:0:20}

    local game_reg="$WINE_PREFIX/game.reg"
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
        printf '"Default Age Of Empires Player Name"="%s"\r\n\r\n' "$pname"
        local exe_name
        for exe_name in Empiresx.exe EmpiresxM.exe Empiresxhd.exe EmpiresxhdM.exe Empiresxhdr.exe EmpiresxhdrM.exe Empiresxr.exe EmpiresxrM.exe; do
            printf '[HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\%s\\DllOverrides]\r\n' "$exe_name"
            printf '"wininet"="native"\r\n\r\n'
        done
    } >"$game_reg"
    WINEDEBUG=-all "$WINE_BIN" 'C:\windows\syswow64\regedit.exe' /S "Z:${game_reg//\//\\}" >/dev/null 2>&1 || true
    stop_wineserver
    rm -f "$game_reg"
}

install_directplay() {
    echo "=== Install DirectPlay (from AOEFULL) ==="
    local dplay_tmp="$WINE_PREFIX/drive_c/dplay-tmp"
    local dplay_exe="" cand f src_f

    for cand in "$GAME_ROOT/Dplay60a.exe" "$GAME_ROOT/data/dplay60a.exe"; do
        if [ -f "$cand" ]; then
            dplay_exe="$cand"
            break
        fi
    done

    if [ -n "$dplay_exe" ]; then
        rm -rf "$dplay_tmp"
        mkdir -p "$dplay_tmp"
        (cd "$GAME_ROOT" && WINEDEBUG=-all "$WINE_BIN" "$dplay_exe" /Q '/T:C:\dplay-tmp' /C >/dev/null 2>&1) || true
        stop_wineserver

        for f in dplayx.dll dpwsockx.dll dpmodemx.dll dplaysvr.exe; do
            src_f=$(find "$dplay_tmp" -maxdepth 1 -type f -iname "$f" -print -quit 2>/dev/null || true)
            if [ -n "$src_f" ]; then
                cp -f "$src_f" "$WINE_PREFIX/drive_c/windows/syswow64/$f"
            fi
        done
        rm -rf "$dplay_tmp"

        local dplay_reg="$WINE_PREFIX/dplay.reg"
        {
            printf 'Windows Registry Editor Version 5.00\r\n\r\n'
            printf '[HKEY_CURRENT_USER\\Software\\Wine\\DllOverrides]\r\n'
            printf '"dplayx"="native,builtin"\r\n'
            printf '"dpwsockx"="native,builtin"\r\n'
            printf '"dpmodemx"="native,builtin"\r\n'
            printf '"dplaysvr.exe"="native,builtin"\r\n\r\n'
        } >"$dplay_reg"
        WINEDEBUG=-all "$WINE_BIN" regedit /S "Z:${dplay_reg//\//\\}" >/dev/null 2>&1 || true
        stop_wineserver
        rm -f "$dplay_reg"
    fi
}

configure_firewall() {
    echo "=== Configure firewall ==="
    if command -v ufw >/dev/null 2>&1; then
        sudo ufw allow 2300:2400/udp
        sudo ufw allow 2300:2400/tcp
        sudo ufw allow 47624/tcp
        sudo ufw allow 47624/udp
        sudo ufw allow from 192.168.0.0/16
        sudo ufw reload || true
    fi
}

create_launcher() {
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

MODE="${1:-fullscreen}"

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

ensure_grab_fullscreen() {
    if grep -q '"GrabFullscreen"="Y"' "$WINEPREFIX/user.reg" 2>/dev/null; then
        return 0
    fi
    local reg="$WINEPREFIX/grab.reg"
    {
        printf 'Windows Registry Editor Version 5.00\r\n\r\n'
        printf '[HKEY_CURRENT_USER\\Software\\Wine\\X11 Driver]\r\n'
        printf '"GrabFullscreen"="Y"\r\n\r\n'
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
        ensure_grab_fullscreen
    fi
    exec 9>&-
elif ! game_running; then
    "$WINESERVER_BIN" -k 2>/dev/null || true
    "$WINESERVER_BIN" -w 2>/dev/null || true
    ensure_grab_fullscreen
fi

# Disable IME for raw English hotkeys in-game
export XMODIFIERS="@im=none"
unset GTK_IM_MODULE QT_IM_MODULE SDL_IM_MODULE CLUTTER_IM_MODULE

export WINEDEBUG="${AOE_WINEDEBUG:--all}"
export WINEDLLOVERRIDES="ddraw=n,b"

cd "$GAME_ROOT"
rc=0
if [ "$MODE" = "--windowed" ] || [ "$MODE" = "windowed" ]; then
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
    "$WINE_BIN" explorer "/desktop=AOE,$RES" Empiresxhd.exe || rc=$?
else
    "$WINE_BIN" Empiresxhd.exe || rc=$?
fi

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
}

install_icon() {
    echo "=== Install desktop icon ==="
    mkdir -p "$ICON_DIR" "$HOME/.local/share/icons"
    if [ -f "$SCRIPT_DIR/icon.png" ]; then
        install -Dm644 "$SCRIPT_DIR/icon.png" "$ICON_FILE"
    elif curl -fsSL --retry 3 "$ICON_URL" -o "$ICON_FILE.tmp"; then
        mv "$ICON_FILE.tmp" "$ICON_FILE"
        chmod 644 "$ICON_FILE"
    else
        rm -f "$ICON_FILE.tmp"
    fi

    if [ -f "$ICON_FILE" ]; then
        cp -f "$ICON_FILE" "$HOME/.local/share/icons/aoe-ror.png"
        if command -v gtk-update-icon-cache >/dev/null 2>&1; then
            gtk-update-icon-cache -q -t -f "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
        fi
    fi
}

create_desktop_entry() {
    echo "=== Create desktop launcher ==="
    mkdir -p "$HOME/.local/share/applications"
    local icon_val="applications-games"
    if [ -f "$ICON_FILE" ]; then
        icon_val="aoe-ror"
    fi

    cat > "$DESKTOP_FILE" << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Age of Empires - Rise of Rome
Comment=Age of Empires Rise of Rome
Exec=$LAUNCHER_BIN
Icon=$icon_val
Terminal=false
Categories=Game;
StartupNotify=true
StartupWMClass=empiresxhd.exe
Actions=windowed;

[Desktop Action windowed]
Name=Play in a window
Exec=$LAUNCHER_BIN --windowed
EOF

    chmod +x "$DESKTOP_FILE"

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$HOME/.local/share/applications" || true
    fi
}

if [ "$UPDATE_ONLY" = 1 ]; then
    if [ ! -x "$WINE_BIN" ] || [ ! -f "$WINE_PREFIX/system.reg" ] || [ ! -f "$GAME_ROOT/Empiresxhd.exe" ]; then
        echo "AOE is not installed yet (missing Wine or game files). Run ./install.sh first." >&2
        exit 1
    fi
    if pgrep -u "$(id -u)" -fi '^[a-z]:\\.*\\empiresxhd\.exe' >/dev/null 2>&1; then
        echo "Please close the game before updating config." >&2
        exit 1
    fi
    apply_prefix_tweaks
    configure_game_registry
    if [ "$DO_FIREWALL" = 1 ]; then
        configure_firewall
    fi
    install_icon
    create_launcher
    create_desktop_entry
    echo "=== Config updated (Wine & game files preserved) ==="
else
    install_deps
    install_wine
    init_prefix
    apply_prefix_tweaks
    extract_game
    configure_game_registry
    install_directplay
    configure_firewall
    install_icon
    create_launcher
    create_desktop_entry
    echo "=== Done ==="
fi

echo "Run game from application menu:"
echo "Age of Empires - Rise of Rome"
echo
echo "Or manually:"
echo "$LAUNCHER_BIN              (borderless fullscreen + cursor lock)"
echo "$LAUNCHER_BIN --windowed   (windowed)"
