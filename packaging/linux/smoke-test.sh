#!/bin/bash
# Opens the installed game on a headless tiling Wayland desktop (sway, a stand-in for Hyprland), checks that its
# window appears under the right name, and saves a screenshot. Needs sway, grim, dbus and ImageMagick.
# Usage: smoke-test.sh screenshot.png [command]
set -euo pipefail
SHOT="$(realpath "$1")"
WORK="$(mktemp -d)"
export HOME="$WORK" XDG_RUNTIME_DIR="$WORK/run" COMMAND="${2:-klondike-noir}" SHOT WORK
mkdir -m 700 "$XDG_RUNTIME_DIR"
export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman GDK_BACKEND=wayland

cat > "$WORK/check.sh" <<'INNER'
$COMMAND > "$WORK/game.log" 2>&1 &
sleep 8
kill -0 $! && touch "$WORK/running"
swaymsg -t get_tree > "$WORK/tree.json"
grim "$SHOT"
swaymsg exit
INNER
cat > "$WORK/config" <<INNER
output HEADLESS-1 resolution 2560x1600 scale 1.6
default_border none
exec bash $WORK/check.sh
INNER
timeout 40 dbus-run-session sway -c "$WORK/config" > "$WORK/sway.log" 2>&1 || true

fail() { echo "FAILED: $1"; cat "$WORK/game.log" "$WORK/sway.log" || true; exit 1; }
[ -e "$WORK/running" ] || fail "the game stopped"
grep -q '"app_id": *"io.github.vanseters.KlondikeNoir"' "$WORK/tree.json" || fail "no game window"
# A table full of cards has thousands of colours; a blank or broken window has a handful.
COLORS="$(identify -format %k "$SHOT")"
[ "$COLORS" -gt 2000 ] || fail "the window looks blank ($COLORS colours)"
echo "OK: the game runs on $(uname -m) ($COLORS colours on screen)"
