#!/usr/bin/env bash
# Build the current Glaze checkout for the tty2 test session.
# Usage: scripts/vm/m4-build.sh [--release]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VM="${GLAZE_VM:-$ROOT/../vm}"
VM_DIR=$(printf '%q' "${GLAZE_VM_DIR:-glaze}")
profile=debug
case "${1:-}" in
    "") ;;
    --release) profile=release ;;
    *) echo "Usage: $0 [--release]" >&2; exit 2 ;;
esac

"$ROOT/scripts/vm/sync-build.sh" --no-build
"$VM" "cd ~/$VM_DIR && . ~/.cargo/env && flock /tmp/heavy-build.lock bash -se -- $profile" <<'VM_BUILD'
profile=$1
flags=()
if [[ "$profile" == release ]]; then
    flags+=(--release)
fi

cargo build --locked -j2 "${flags[@]}" \
    -p glaze-cli -p glaze-service -p glaze-session -p glaze-compositor
for app in glaze-shell glaze-settings; do
    cargo build --locked -j2 "${flags[@]}" --manifest-path "apps/$app/Cargo.toml"
done
VM_BUILD
"$ROOT/scripts/vm/m4-deploy.sh" "$profile"
