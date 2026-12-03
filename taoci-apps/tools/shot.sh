#!/usr/bin/env bash
# shot.sh NAME : grim the live tty1 Sway output (wayland-1) into taoci-apps/screens/NAME.png
set -e
D="$(cd "$(dirname "$0")/.." && pwd)"
/Users/xavi/fedeos/vm 'XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 grim /tmp/taoci-shot.png'
/Users/xavi/fedeos/vm 'base64 /tmp/taoci-shot.png' | base64 -D > "$D/screens/$1.png"
echo "$D/screens/$1.png"
