#!/bin/sh
# Install Ara for the current user, with the menu entry and the icon in the
# places a desktop reads. No root, no package manager, nothing to uninstall but
# the four paths named at the end.
#
#   ./install.sh              # into ~/.local
#   PREFIX=/usr/local ./install.sh
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prefix=${PREFIX:-$HOME/.local}
bindir=$prefix/bin
appdir=$prefix/share/applications
icondir=$prefix/share/icons/hicolor

install -d "$bindir" "$appdir"
install -m 0755 "$here/ara" "$bindir/ara"

for png in "$here"/icons/ara-*.png; do
  [ -e "$png" ] || { echo "install.sh: no icons beside this script" >&2; exit 1; }
  size=$(basename "$png" .png)
  size=${size#ara-}
  install -d "$icondir/${size}x${size}/apps"
  install -m 0644 "$png" "$icondir/${size}x${size}/apps/ara.png"
done

install -m 0644 "$here/ara.desktop" "$appdir/ara.desktop"

# Refresh the menu and the icon cache when the tools are here; a machine
# without them still has a working entry, it just shows up on next login.
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$appdir" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t "$icondir" >/dev/null 2>&1 || true

printf 'ara      %s\n' "$bindir/ara"
printf 'menu     %s\n' "$appdir/ara.desktop"
printf 'icons    %s/*/apps/ara.png\n' "$icondir"
printf '\nIf %s is not on your PATH, add it: export PATH="%s:$PATH"\n' "$bindir" "$bindir"
