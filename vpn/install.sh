#!/bin/zsh
# Symlinks fastpi-vpn.sh to ~/bin for the "fastpi VPN" Shortcut (Control Center has trouble with deep paths).

set -e

SCRIPT_DIR="${0:A:h}"
SOURCE="$SCRIPT_DIR/fastpi-vpn.sh"
TARGET="$HOME/bin/fastpi-vpn.sh"

mkdir -p "$HOME/bin"
ln -sf "$SOURCE" "$TARGET"

echo "Symlink installed:"
echo "  $TARGET -> $SOURCE"
echo
echo "Shortcut: double-click $SCRIPT_DIR/fastpi-VPN.shortcut, or build it by hand (see vpn.md)."
echo "$("$TARGET" --version)"
