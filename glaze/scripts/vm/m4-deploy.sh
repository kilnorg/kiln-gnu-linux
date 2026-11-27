#!/usr/bin/env bash
# Deploy a complete, single-profile build from the current VM checkout to tty2.
# Usage: scripts/vm/m4-deploy.sh [debug|release] (default: debug)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VM="${GLAZE_VM:-$ROOT/../vm}"
VM_DIR=$(printf '%q' "${GLAZE_VM_DIR:-glaze}")
profile="${1:-debug}"
case "$profile" in
    debug|release) ;;
    *) echo "Usage: $0 [debug|release]" >&2; exit 2 ;;
esac

"$VM" "cd ~/$VM_DIR && bash -se -- $profile" <<'VM_DEPLOY'
profile=$1
target="$HOME/.local/glaze-m4/bin"
binaries=(
    "target/$profile/glaze-compositor"
    "target/$profile/glaze-toplevel-ctl"
    "target/$profile/glaze-session"
    "target/$profile/glaze-service"
    "target/$profile/glaze"
    "apps/glaze-shell/target/$profile/glaze-shell"
    "apps/glaze-settings/target/$profile/glaze-settings"
)
for binary in "${binaries[@]}"; do
    if [[ ! -x "$binary" ]]; then
        printf '[vm] Missing %s/%s. Build the %s profile with scripts/vm/m4-build.sh first.\n' "$PWD" "$binary" "$profile" >&2
        exit 1
    fi
done
mkdir -p "$target"
install -m 755 -- "${binaries[@]}" "$target/"
printf '[vm] Deployed %s build from %s to %s\n' "$profile" "$PWD" "$target"
VM_DEPLOY
