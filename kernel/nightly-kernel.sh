#!/bin/bash
# Cron job on the build host: rebuild the Taoci kernel when Debian testing's
# linux source or Taoci's config/patches change, test DKMS, stage it for CI.
#   crontab:  0 1 * * * $HOME/taoci-kernel/src/kernel/nightly-kernel.sh >> $HOME/taoci-kernel/nightly.log 2>&1
# State lives in $TAOCI_KSTATE (default ~/taoci-kernel): src/ (a clone of
# taoci-gnu-linux at $TAOCI_BRANCH, default beta) and state ("<source> <hash> <rev>").
set -euo pipefail
S="${TAOCI_KSTATE:-$HOME/taoci-kernel}"; BR="${TAOCI_BRANCH:-beta}"
mkdir -p "$S"; cd "$S"
exec 9>"$S/.lock"; flock -n 9 || { echo "$(date -Is) another kernel build is running"; exit 0; }
[ -d src/.git ] || git clone -q https://github.com/taocilinux/taoci-gnu-linux.git src
git -C src fetch -q origin "$BR" && git -C src reset -q --hard "origin/$BR"
K=src/kernel
srcver=$(curl -fsSL https://deb.debian.org/debian/dists/forky/main/source/Sources.xz | xz -dc |
  awk '/^Package: /{p=$2} /^Version: /{if (p=="linux") print $2}' | sort -V | tail -1)
[ -n "$srcver" ] || { echo "$(date -Is) cannot read forky's linux version"; exit 1; }
hash=$(cd "$K" && cat config/taoci.config patches/series $(grep -v '^\s*\(#\|$\)' patches/series | sed 's|^|patches/|') | sha256sum | cut -c1-16)
read -r o_src o_hash o_rev < state 2>/dev/null || { o_src=; o_hash=; o_rev=0; }
if [ "$srcver" = "$o_src" ] && [ "$hash" = "$o_hash" ]; then echo "$(date -Is) linux $srcver, config $hash: up to date"; exit 0; fi
rev=1; [ "$srcver" = "$o_src" ] && rev=$((o_rev + 1))
echo "$(date -Is) building linux $srcver config $hash rev $rev"
out="$S/out"; rm -rf "$out"; mkdir -p "$out"
TAOCI_KOUT="$out" "$K/build-kernel.sh" --source-version "$srcver" --rev "$rev"
"$K/publish-incoming.sh" "$(ls -1d "$out"/*_* | head -1)"
echo "$srcver $hash $rev" > state
echo "$(date -Is) done"
