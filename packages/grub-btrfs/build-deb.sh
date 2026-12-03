#!/usr/bin/env bash
# Build grub-btrfs (Antynea/grub-btrfs; not in Debian) as a Taoci package: GRUB submenu entries for
# Btrfs snapshots, kept current by grub-btrfsd. Configured for Debian's GRUB paths.
#   packages/grub-btrfs/build-deb.sh [OUTDIR]        (default ./out-grub-btrfs)
# Environment: GRUB_BTRFS_TAG (default below), TAOCI_DOCKER.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TAG="${GRUB_BTRFS_TAG:-v4.14}"
if [ "${1:-}" != --in-container ]; then
  OUT="$(mkdir -p "${1:-out-grub-btrfs}" && cd "${1:-out-grub-btrfs}" && pwd)"
  "${TAOCI_DOCKER:-docker}" run --rm -v "$HERE":/pkg:ro -v "$OUT":/out -e TAG="$TAG" \
    -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" debian:forky bash /pkg/build-deb.sh --in-container
  exit 0
fi
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq && apt-get install -y -qq --no-install-recommends git make ca-certificates >/dev/null
git clone -q --depth 1 --branch "$TAG" https://github.com/Antynea/grub-btrfs.git /src
D=/deb; rm -rf "$D"
make -s -C /src install DESTDIR="$D" PREFIX=/usr SYSTEMD=true OPENRC=false INITCPIO=false GRUB_UPDATE_EXCLUDE=true >/dev/null
CFG="$D/etc/default/grub-btrfs/config"
[ -f "$CFG" ] && [ -x "$D/etc/grub.d/41_snapshots-btrfs" ] && [ -f "$D/usr/bin/grub-btrfsd" ] || { echo "unexpected grub-btrfs install layout" >&2; find "$D" >&2; exit 1; }
# Debian: grub-mkconfig, not grub2-mkconfig; library in /usr/share/grub
cat >> "$CFG" <<'CFGEOF'

# Taoci GNU/Linux (Debian GRUB paths)
GRUB_BTRFS_MKCONFIG=/usr/sbin/grub-mkconfig
GRUB_BTRFS_SCRIPT_CHECK=grub-script-check
GRUB_BTRFS_MKCONFIG_LIB=/usr/share/grub/grub-mkconfig_lib
GRUB_BTRFS_SUBMENUNAME="Taoci snapshots"
GRUB_BTRFS_LIMIT="20"
CFGEOF
chmod 755 "$D/usr/bin/grub-btrfsd"; gzip -9n "$D"/usr/share/man/man8/*.8
rm -rf "$D/usr/share/doc" "$D/usr/share/licenses"; install -Dm644 /src/LICENSE "$D/usr/share/doc/grub-btrfs/copyright"
mkdir -p "$D/DEBIAN"
printf '/etc/default/grub-btrfs/config\n/etc/grub.d/41_snapshots-btrfs\n' > "$D/DEBIAN/conffiles"
cat > "$D/DEBIAN/control" <<CTL
Package: grub-btrfs
Version: ${TAG#v}-1taoci2
Architecture: all
Section: admin
Priority: optional
Maintainer: Taoci GNU/Linux <packages@taocilinux.org>
Depends: grub-common, btrfs-progs, inotify-tools, bash
Homepage: https://github.com/Antynea/grub-btrfs
Description: GRUB menu entries for booting Btrfs snapshots
 Adds a "Taoci snapshots" submenu to GRUB with an entry for each Snapper
 snapshot. grub-btrfsd watches /.snapshots and regenerates the submenu
 when snapshots are created or removed.
CTL
cat > "$D/DEBIAN/postinst" <<'SH'
#!/bin/sh
set -e
if [ "$1" = configure ] && [ -d /run/systemd/system ]; then systemctl daemon-reload >/dev/null 2>&1 || true; fi
# grub-btrfsd is not enabled here: taoci-snapshot-setup enables it on the Taoci Btrfs layout only (not in the
# live image, not on ext4 installs).
SH
cat > "$D/DEBIAN/prerm" <<'SH'
#!/bin/sh
set -e
if [ "$1" = remove ]; then systemctl disable --now grub-btrfsd.service >/dev/null 2>&1 || true; fi
SH
chmod 755 "$D/DEBIAN/postinst" "$D/DEBIAN/prerm"
rm -f /out/*.deb /out/SHA256SUMS
dpkg-deb --root-owner-group -Zxz --build "$D" "/out/grub-btrfs_${TAG#v}-1taoci2_all.deb" >/dev/null
( cd /out && sha256sum -- *.deb > SHA256SUMS )
chown -R "$HOST_UID:$HOST_GID" /out
ls /out
