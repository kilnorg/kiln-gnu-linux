#!/bin/sh
# Stage a directory of built .deb files (with SHA256SUMS) as package set <name> at
# $EXTRAS_ROOT/<name>/ (https://iso.taocilinux.org/extras/<name>/), replacing the previous
# contents in one rename. taocilinux/taoci-apt (scripts/import-extras.sh) imports every set it lists.
#   packages/stage-set.sh <name> <dir>
set -eu
name=${1:?usage: stage-set.sh <name> <dir>}; src=${2:?usage: stage-set.sh <name> <dir>}
root=${EXTRAS_ROOT:-/srv/iso/extras}
case "$name" in *[!a-z0-9-]*|'') echo "stage-set: bad set name '$name'" >&2; exit 1 ;; esac
(cd "$src" && sha256sum -c --quiet SHA256SUMS)
mkdir -p "$root"; rm -rf "$root/.$name.new" "$root/.$name.old"
mkdir "$root/.$name.new"; cp "$src"/*.deb "$src/SHA256SUMS" "$root/.$name.new/"
[ -d "$root/$name" ] && mv "$root/$name" "$root/.$name.old"
mv "$root/.$name.new" "$root/$name"; rm -rf "$root/.$name.old"
echo "staged $name: $(cd "$root/$name" && ls *.deb | tr '\n' ' ')"
