#!/bin/sh
# Stage a finished kernel build for CI: copies <out>/<krel>_<pkgver>/ to
# $KERNEL_ROOT/<krel>_<pkgver>/ (served at https://iso.taocilinux.org/kernel/),
# then points $KERNEL_ROOT/latest at it. taocilinux/taoci-apt's publish workflow
# fetches latest, checks SHA256SUMS, signs vmlinuz with the Taoci MOK and adds
# the packages to the signed APT repository. The MOK and the archive key never
# live on the build host; only SHA256SUMS is signed here, with the staging key.
# A package version at or below the one already staged is refused.
#   kernel/publish-incoming.sh <build dir>
set -eu
src=${1:?usage: publish-incoming.sh <build dir>}
root=${KERNEL_ROOT:-/srv/iso/kernel}
keep=${KERNEL_KEEP:-3}
[ -f "$src/SHA256SUMS" ] && [ -f "$src/build.json" ] || { echo "publish: $src is not a kernel build" >&2; exit 1; }
(cd "$src" && sha256sum -c --quiet SHA256SUMS)
# Sign SHA256SUMS with the build host's staging key (OpenSSH, namespace taoci-stage). taoci-apt CI pins
# its public half (keys/stage-allowed-signers) and refuses unsigned or foreign checksum lists.
key=${TAOCI_STAGE_KEY:-$HOME/.taoci-stage-key}
[ -f "$key" ] || { echo "no staging key $key; create it once: ssh-keygen -t ed25519 -N '' -C taoci-build-host -f $key" >&2; exit 1; }
name=$(basename "$src")
new=${name#*_}
if [ -f "$root/latest" ]; then
  cur=$(cat "$root/latest"); cur=${cur#*_}
  dpkg --compare-versions "$new" gt "$cur" || { echo "publish: $new is not newer than the staged $cur; raise the Taoci revision" >&2; exit 1; }
fi
mkdir -p "$root"
rm -rf "$root/.incoming-$name"
cp -r "$src" "$root/.incoming-$name"        # dot dirs are hidden by nginx
rm -f "$root/.incoming-$name/SHA256SUMS.sig"
ssh-keygen -q -Y sign -f "$key" -n taoci-stage "$root/.incoming-$name/SHA256SUMS"   # writes SHA256SUMS.sig
rm -rf "$root/$name"; mv "$root/.incoming-$name" "$root/$name"
printf '%s\n' "$name" > "$root/.latest" && mv "$root/.latest" "$root/latest"
ls -1d "$root"/[0-9]*_* 2>/dev/null | sort -V -r | tail -n +"$((keep + 1))" | xargs -r rm -rf --
echo "published $root/$name"
