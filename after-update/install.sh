#!/opt/homebrew/bin/bash
# Links after-update into ~/.local/bin and its fish completion. Safe to re-run.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

ok() { printf '   \033[32m✓\033[0m  %s\n' "$*"; }
symlink() {
    mkdir -p "$(dirname "$2")"
    ln -sf "$1" "$2"
    ok "$(basename "$2") → $1"
}

chmod +x "$SCRIPT_DIR/after-update.sh"
symlink "$SCRIPT_DIR/after-update.sh" ~/.local/bin/after-update
symlink "$SCRIPT_DIR/completions/after-update.fish" ~/.config/fish/completions/after-update.fish

echo
echo "All done. Run: after-update"
