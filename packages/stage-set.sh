#!/bin/sh
# Stage a directory of built .deb files (with SHA256SUMS) as package set <name> at
# $EXTRAS_ROOT/<name>/ (https://iso.taocilinux.org/extras/<name>/), replacing the previous
# contents in one rename. taocilinux/taoci-apt (scripts/import-extras.sh) imports every set it lists.
#   packages/stage-set.sh <name> <dir>
set -eu
name=${1:?usage: stage-set.sh <name> <dir>}; src=${2:?usage: stage-set.sh <name> <dir>}
root=${EXTRAS_ROOT:-/srv/iso/extras}
case "$name" in *[!a-z0-9-]*|'') echo "stage-set: bad set name '$name'" >&2; exit 1 ;; esac
# Sign SHA256SUMS with the build host's staging key (OpenSSH, namespace taoci-stage). taoci-apt CI pins
# its public half (keys/stage-allowed-signers) and refuses unsigned or foreign checksum lists.
key=${TAOCI_STAGE_KEY:-$HOME/.taoci-stage-key}
[ -f "$key" ] || { echo "no staging key $key; create it once: ssh-keygen -t ed25519 -N '' -C taoci-build-host -f $key" >&2; exit 1; }
# An empty SHA256SUMS stages an empty set: CI then drops the set's packages from the repository.
[ ! -s "$src/SHA256SUMS" ] || (cd "$src" && sha256sum -c --quiet SHA256SUMS)
mkdir -p "$root"; rm -rf "$root/.$name.new" "$root/.$name.old"
mkdir "$root/.$name.new"; cp "$src/SHA256SUMS" "$root/.$name.new/"
awk '{print $2}' "$src/SHA256SUMS" | while read -r f; do cp "$src/$f" "$root/.$name.new/"; done
ssh-keygen -q -Y sign -f "$key" -n taoci-stage "$root/.$name.new/SHA256SUMS"   # writes SHA256SUMS.sig
[ -d "$root/$name" ] && mv "$root/$name" "$root/.$name.old"
mv "$root/.$name.new" "$root/$name"; rm -rf "$root/.$name.old"
echo "staged $name: $(awk '{printf "%s ", $2}' "$root/$name/SHA256SUMS")"
