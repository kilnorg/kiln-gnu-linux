#!/usr/bin/env bash
# Build the Taoci kernel: Debian testing's patched linux source + Taoci config
# fragment (config/taoci.config) + Taoci patches (patches/series), packaged with
# `make bindeb-pkg`, then checked against DKMS drivers (NVIDIA, Broadcom wl).
#
#   kernel/build-kernel.sh [--source-version VER] [--rev N] [--skip-dkms]
#
# Host side: builds the Docker image taoci-kernel-builder from kernel/Dockerfile
# and reruns this script inside it. Needs ~40 GB free in $TAOCI_KWORK.
# Output: $TAOCI_KOUT/<krel>_<pkgver>/ with
#   linux-image-<krel>_<pkgver>_amd64.deb     (vmlinuz unsigned: CI signs it with the Taoci MOK)
#   linux-headers-<krel>_<pkgver>_amd64.deb
#   linux-image-taoci_<pkgver>_amd64.deb      (meta: always the newest Taoci kernel)
#   linux-headers-taoci_<pkgver>_amd64.deb    (meta)
#   SHA256SUMS, build.json, dkms.log
# <krel> is <upstream>-<debian rev>-taoci<N> (e.g. 7.3.6-1-taoci1); <pkgver> is <upstream>-<debian rev>+taoci<N>.
# Environment: TAOCI_KWORK (work dir, default /srv/mirrors/build/kernel/work or ~/kernel-work),
#   TAOCI_KOUT (output, default <work>/../out), TAOCI_DOCKER (default docker).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRCVER=""; REV=1; DKMS=1; INSIDE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --source-version) SRCVER="$2"; shift ;;
    --rev) REV="$2"; shift ;;
    --skip-dkms) DKMS=0 ;;
    --in-container) INSIDE=1 ;;
    -h|--help) sed -n '2,21p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done
case "$REV" in ''|*[!0-9]*) echo "--rev must be a number" >&2; exit 2 ;; esac
log() { printf '\n\033[1;31m[taoci-kernel]\033[0m %s\n' "$*"; }

# ------------------------------------------------------------------------------------------- host side
if [ "$INSIDE" = 0 ]; then
  DOCKER="${TAOCI_DOCKER:-docker}"
  if [ -n "${TAOCI_KWORK:-}" ]; then WORK="$TAOCI_KWORK"
  elif mkdir -p /srv/mirrors/build/kernel/work 2>/dev/null; then WORK=/srv/mirrors/build/kernel/work
  else WORK="$HOME/kernel-work"; fi
  OUT="${TAOCI_KOUT:-$(dirname "$WORK")/out}"
  mkdir -p "$WORK" "$OUT"
  log "builder image"
  "$DOCKER" build --platform linux/amd64 -q -t taoci-kernel-builder "$HERE" >/dev/null
  log "building (work $WORK, out $OUT)"
  "$DOCKER" run --rm --platform linux/amd64 \
    -v "$HERE":/kernel:ro -v "$WORK":/work -v "$OUT":/out \
    -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
    taoci-kernel-builder bash /kernel/build-kernel.sh --in-container \
      ${SRCVER:+--source-version "$SRCVER"} --rev "$REV" $([ "$DKMS" = 0 ] && echo --skip-dkms)
  exit 0
fi

# -------------------------------------------------------------------------------------- container side
[ "$(id -u)" = 0 ] || { echo "--in-container must run as root" >&2; exit 1; }
K=/kernel; W=/work; JOBS="$(nproc)"
apt-get update -qq

# ---- 1. Debian testing's linux source (Debian patches applied by dpkg-source)
[ -n "$SRCVER" ] || SRCVER="$(apt-cache showsrc linux | awk '/^Version:/{print $2}' | while read -r v; do
  if [ -z "${best:-}" ] || dpkg --compare-versions "$v" gt "$best"; then best="$v"; fi; echo "$best"; done | tail -1)"
[ -n "$SRCVER" ] || { echo "cannot find the linux source version in forky" >&2; exit 1; }
log "Debian linux source $SRCVER"
rm -rf "$W/src" "$W/dl"; mkdir -p "$W/dl"
( cd "$W/dl" && apt-get source -qq --download-only "linux=$SRCVER" )
dpkg-source -x "$(ls "$W"/dl/linux_*.dsc)" "$W/src" >/dev/null
cd "$W/src"
UPVER="$(make -s kernelversion)"
DEBREV="${SRCVER##*-}"
PKGVER="${UPVER}-${DEBREV}+taoci${REV}"
# The release names the ABI: a rebuild (new Debian revision or Taoci rev) installs beside the running kernel
# instead of overwriting its /lib/modules with modules signed by a key that kernel does not trust.
DEBREV_ID="$(printf '%s' "$DEBREV" | tr -c 'a-z0-9.+' '.')"
# The release must end in the flavour (-taoci): live-build finds the kernel as vmlinuz-*-taoci.
KLOCAL="-${DEBREV_ID}.${REV}-taoci"
KREL="${UPVER}${KLOCAL}"

# ---- 2. Debian's amd64 config, from the matching linux-image package
IMGPKG="$(apt-cache depends linux-image-amd64 2>/dev/null | awk '/Depends: linux-image-[0-9]/{print $2; exit}')"
[ -n "$IMGPKG" ] || { echo "cannot resolve linux-image-amd64" >&2; exit 1; }
ABI="${IMGPKG#linux-image-}"
# the config has moved between packages over time (/boot/config-<abi> in linux-image-*,
# now /usr/lib/modules/<abi>/config in linux-base-*): look in the image and its <abi> dependencies
( cd "$W/dl" && apt-get download -qq "$IMGPKG" $(apt-cache depends "$IMGPKG" | awk -v a="$ABI" '/Depends: linux-/ && substr($2, length($2) - length(a) + 1) == a {print $2}') )
found=""
for d in "$W"/dl/linux-*"${ABI}"_*.deb; do
  path="$(dpkg-deb -c "$d" | awk '{print $NF}' | grep -xF -e "./boot/config-${ABI}" -e "./usr/lib/modules/${ABI}/config" | head -1 || true)"
  [ -n "$path" ] || continue
  dpkg-deb --fsys-tarfile "$d" | tar -xO "$path" > .config; found="$d"; break
done
[ -n "$found" ] || { echo "no kernel config found in the $ABI packages" >&2; exit 1; }
IMGVER="$(dpkg-deb -f "$found" Version)"
[ "$IMGVER" = "$SRCVER" ] || log "note: config from $(basename "$found") ($IMGVER), source is $SRCVER (olddefconfig fills the gap)"
rm -rf debian   # Debian's packaging; bindeb-pkg writes its own debian/

# ---- 3. Taoci patches
{ grep -v '^\s*\(#\|$\)' "$K/patches/series" || true; } | while read -r p; do
  log "patch $p"; patch -p1 --forward --batch < "$K/patches/$p"
done

# ---- 4. config: Debian + Taoci fragment, and prove every fragment line survived
scripts/kconfig/merge_config.sh -m .config "$K/config/taoci.config" >/dev/null
scripts/config --set-str LOCALVERSION "$KLOCAL"
make -s olddefconfig
missing=0
while IFS= read -r line; do
  case "$line" in
    CONFIG_*=*) grep -qxF "$line" .config || { echo "config: wanted '$line', got '$(grep "^${line%%=*}=" .config || echo unset)'"; missing=1; } ;;
    "# CONFIG_"*" is not set") o="${line#\# }"; o="${o%% *}"
      if grep -q "^$o=" .config; then echo "config: wanted $o unset, got '$(grep "^$o=" .config)'"; missing=1; fi ;;
  esac
done < "$K/config/taoci.config"
[ "$missing" = 0 ] || { echo "config fragment did not apply cleanly (see above)" >&2; exit 1; }
[ "$(make -s kernelrelease)" = "$KREL" ] || { echo "kernelrelease $(make -s kernelrelease) != $KREL" >&2; exit 1; }

# ---- 5. build the packages
log "make bindeb-pkg $KREL ($PKGVER), -j$JOBS"
rm -f "$W"/*.deb "$W"/*.buildinfo "$W"/*.changes
export KBUILD_BUILD_USER=taoci KBUILD_BUILD_HOST=taocilinux.org KDEB_COMPRESS=xz
make -s -j"$JOBS" bindeb-pkg KDEB_PKGVERSION="$PKGVER" KDEB_SOURCENAME=linux-taoci \
  DPKG_FLAGS=-d > "$W/build.log" 2>&1 || { tail -n 80 "$W/build.log" >&2; echo "kernel build failed (full log: $W/build.log)" >&2; exit 1; }
IMG_DEB="$W/linux-image-${KREL}_${PKGVER}_amd64.deb"
HDR_DEB="$W/linux-headers-${KREL}_${PKGVER}_amd64.deb"
[ -f "$IMG_DEB" ] && [ -f "$HDR_DEB" ] || { echo "bindeb-pkg did not produce $IMG_DEB and $HDR_DEB" >&2; ls "$W"/*.deb >&2 || true; exit 1; }

# ---- 6. meta packages: linux-image-taoci / linux-headers-taoci track the newest Taoci kernel
meta() { # name depends description
  local d; d="$(mktemp -d)"; mkdir -p "$d/DEBIAN" "$d/usr/share/doc/$1"
  cat > "$d/DEBIAN/control" <<CTL
Package: $1
Version: $PKGVER
Architecture: amd64
Section: kernel
Priority: optional
Maintainer: Taoci GNU/Linux <packages@taocilinux.org>
Depends: $2
Description: $3
 Taoci GNU/Linux kernel, built from Debian testing's linux source with
 full preemption, a 1000 Hz tick, BBR, multi-gen LRU and zstd zswap.
 This metapackage always depends on the newest Taoci kernel.
CTL
  printf 'Taoci kernel metapackage. Source: https://github.com/taocilinux/taoci-gnu-linux/tree/beta/kernel\n' \
    > "$d/usr/share/doc/$1/README"
  dpkg-deb --root-owner-group -Zxz --build "$d" "$W/${1}_${PKGVER}_amd64.deb" >/dev/null
  rm -rf "$d"
}
meta linux-image-taoci "linux-image-${KREL} (= ${PKGVER})" "Taoci GNU/Linux kernel image (metapackage)"
meta linux-headers-taoci "linux-headers-${KREL} (= ${PKGVER}), linux-image-taoci (= ${PKGVER})" \
  "Header files for the Taoci GNU/Linux kernel (metapackage)"

# ---- 7. DKMS: the proprietary drivers Taoci's driver manager offers must build against this kernel
: > "$W/dkms.log"
if [ "$DKMS" = 1 ]; then
  log "DKMS check: nvidia-kernel-dkms, broadcom-sta-dkms against $KREL"
  apt-get install -y -qq "$HDR_DEB" >/dev/null
  apt-get install -y -qq --no-install-recommends dkms nvidia-kernel-dkms broadcom-sta-dkms >>"$W/dkms.log" 2>&1 || true
  fail=0
  for m in nvidia-current broadcom-sta; do
    v="$(ls /usr/src | sed -n "s/^$m-//p" | sort -V | tail -1)"
    [ -n "$v" ] || { echo "dkms: $m source not installed" | tee -a "$W/dkms.log"; fail=1; continue; }
    dkms build -m "$m" -v "$v" -k "$KREL" >>"$W/dkms.log" 2>&1 || true
    if dkms status -m "$m" -v "$v" -k "$KREL" | grep -qE ': (built|installed)'; then
      echo "dkms: $m $v builds against $KREL" | tee -a "$W/dkms.log"
    else
      echo "dkms: $m $v FAILED against $KREL (see dkms.log)" | tee -a "$W/dkms.log"; fail=1
    fi
  done
  [ "$fail" = 0 ] || { tail -n 60 "$W/dkms.log" >&2; exit 1; }
fi

# ---- 8. collect
DEST="/out/${KREL}_${PKGVER}"
rm -rf "$DEST"; mkdir -p "$DEST"
mv "$IMG_DEB" "$HDR_DEB" "$W/linux-image-taoci_${PKGVER}_amd64.deb" "$W/linux-headers-taoci_${PKGVER}_amd64.deb" "$DEST/"
cp "$W/dkms.log" "$DEST/"
cfghash="$(cat "$K/config/taoci.config" "$K/patches/series" $(grep -v '^\s*\(#\|$\)' "$K/patches/series" | sed "s|^|$K/patches/|") | sha256sum | cut -c1-16)"
cat > "$DEST/build.json" <<JSON
{"krel": "$KREL", "pkgver": "$PKGVER", "debian_source": "$SRCVER", "taoci_rev": $REV, "config_hash": "$cfghash", "built": "$(date -u +%Y-%m-%dT%H:%M:%SZ)", "dkms_checked": $([ "$DKMS" = 1 ] && echo true || echo false)}
JSON
( cd "$DEST" && sha256sum -- *.deb > SHA256SUMS )
rm -f "$W"/*.deb "$W"/*.buildinfo "$W"/*.changes
chown -R "${HOST_UID:-0}:${HOST_GID:-0}" "$DEST"
log "done: $DEST"; ls -l "$DEST"
