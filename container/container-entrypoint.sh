#!/bin/sh
# Entry point for the rouvy container. Seeds /data from the template
# prefix baked into the image on first run, updates ROUVY program files
# when the image contains a newer build, then launches ROUVY under the
# patched Wine overlay.
set -e

DATA_DIR="${DATA_DIR:-/data}"
PREFIX="$DATA_DIR/prefix"
TEMPLATE="/opt/rouvy-prefix"
WINE=/opt/wine-overlay/bin/wine
WINESERVER=/opt/wine-overlay/bin/wineserver
ROUVY_REL="drive_c/Program Files/VirtualTraining/Rouvy"

if [ ! -d "$DATA_DIR" ]; then
    echo "no $DATA_DIR mounted; pass '-v rouvy-data:/data' to podman run" >&2
    exit 1
fi

template_exe="$TEMPLATE/$ROUVY_REL/Rouvy.exe"
installed_exe="$PREFIX/$ROUVY_REL/Rouvy.exe"
template_id="$(sha256sum "$template_exe" | awk '{print $1}')"
overlay_id="$(sha256sum \
    /opt/wine-overlay/lib/wine/x86_64-windows/dnsapi.dll \
    /opt/wine-overlay/lib/wine/x86_64-windows/msvcp140.dll \
    /opt/wine-overlay/lib/wine/x86_64-windows/winebth.sys \
    /opt/wine-overlay/lib/wine/x86_64-windows/windows.devices.bluetooth.dll \
    /opt/wine-overlay/lib/wine/x86_64-unix/winebth.so \
    | sha256sum | awk '{print $1}')"

if [ ! -f "$PREFIX/.installed" ]; then
    echo "seeding Wine prefix in $PREFIX from $TEMPLATE ..."
    mkdir -p "$PREFIX"
    cp -a --no-preserve=ownership "$TEMPLATE/." "$PREFIX/"
    printf '%s\n' "$template_id" > "$PREFIX/.image-rouvy-id"
    printf '%s\n' "$overlay_id" > "$PREFIX/.wine-overlay-id"
    touch "$PREFIX/.installed"
elif [ "$(cat "$PREFIX/.image-rouvy-id" 2>/dev/null || true)" != "$template_id" ]; then
    template_mtime="$(stat -c %Y "$template_exe")"
    installed_mtime=0
    if [ -f "$installed_exe" ]; then
        installed_mtime="$(stat -c %Y "$installed_exe")"
    fi
    if [ "$template_mtime" -gt "$installed_mtime" ]; then
        echo "updating ROUVY in $PREFIX from container image ..."
        rm -rf "$PREFIX/$ROUVY_REL.new"
        mkdir -p "$(dirname "$PREFIX/$ROUVY_REL")"
        cp -a --no-preserve=ownership "$TEMPLATE/$ROUVY_REL" "$PREFIX/$ROUVY_REL.new"
        rm -rf "$PREFIX/$ROUVY_REL"
        mv "$PREFIX/$ROUVY_REL.new" "$PREFIX/$ROUVY_REL"
    fi
    printf '%s\n' "$template_id" > "$PREFIX/.image-rouvy-id"
fi

if [ -z "$XDG_RUNTIME_DIR" ] || [ ! -w "$XDG_RUNTIME_DIR" ]; then
    export XDG_RUNTIME_DIR="/tmp/xdg-$(id -u)"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR"
fi

# Keep the Windows profile under drive_c/users/root (matching /opt/rouvy-prefix)
# even when running as the host UID via --userns=keep-id.
export USER=root
export WINEPREFIX="$PREFIX"
export WINEDEBUG="${WINEDEBUG:--all}"

# Drivers like winebth.sys are loaded once per wineserver, so make sure no
# stale server from a prior run is still around.
"$WINESERVER" -k 2>/dev/null || true

if [ "$(cat "$PREFIX/.wine-overlay-id" 2>/dev/null || true)" != "$overlay_id" ]; then
    echo "updating Wine prefix in $PREFIX ..."
    WINEDLLOVERRIDES="mscoree,mshtml=" "$WINE" wineboot -u
    "$WINESERVER" -w
    printf '%s\n' "$overlay_id" > "$PREFIX/.wine-overlay-id"
fi

rouvy_exe="$installed_exe"

if [ -n "$ROUVY_DESKTOP" ]; then
    # Register the desktop under its own name so Wine uses this size for the
    # virtual-desktop window and Rouvy's internal layout is sized for it.
    "$WINE" reg add "HKCU\\Software\\Wine\\Explorer\\Desktops" \
        /v "${ROUVY_DESKTOP_NAME:-rouvy}" /t REG_SZ /d "$ROUVY_DESKTOP" /f \
        >/dev/null 2>&1
    "$WINESERVER" -w
    if [ $# -eq 0 ]; then
        set -- "$rouvy_exe"
    fi
    set -- explorer "/desktop=${ROUVY_DESKTOP_NAME:-rouvy},$ROUVY_DESKTOP" "$@"
elif [ $# -eq 0 ]; then
    set -- "$rouvy_exe"
fi

# Wait for wineserver after the initial process exits so background Wine
# children (such as ROUVY's NSIS self-updater) can finish before the
# container terminates.
trap '"$WINESERVER" -k 2>/dev/null || true' INT TERM
rc=0
"$WINE" "$@" || rc=$?
"$WINESERVER" -w
exit "$rc"
