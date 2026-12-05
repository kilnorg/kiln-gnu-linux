#!/usr/bin/env bash
# Stage the NON-apt parts of Taoci GNU/Linux (built Glaze session, Taoci apps, Plymouth theme) into
# config/includes.chroot, so `lb build` bakes in exactly what runs on the dev VM.
# Run ON THE VM, after `scripts/vm/sync-build.sh --install` (Glaze in ~/.local) and `taoci-apps/build-all.sh` (apps in /usr/local).
# Everything staged here is gitignored (binary build output). Safe to re-run.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INC="$HERE/config/includes.chroot"
LOCAL_SRC="${TAOCI_LOCAL:-/usr/local}"          # Taoci apps (build-all.sh installs here)
GLAZE_SRC="${GLAZE_PREFIX:-$HOME/.local}"       # deployed Glaze binaries (sync-build.sh --install)
GLAZE_REPO="${GLAZE_REPO:-$HOME/glaze-comp}"    # synced repo checkout (themes, assets, sway.conf)
mkdir -p "$INC/usr/local" "$INC/usr/share/plymouth/themes" "$INC/etc/skel/.config/glaze"

echo "== Taoci base defaults"
mkdir -p "$INC/usr/share/taoci"
dpkg-deb --root-owner-group --build "$HERE/../deb/taoci-base" "$INC/usr/share/taoci/taoci-base.deb"
dpkg-deb --root-owner-group --build "$HERE/../deb/taoci-snapshot" "$INC/usr/share/taoci/taoci-snapshot.deb"
dpkg-deb --root-owner-group --build "$HERE/../deb/taoci-tools-helper" "$INC/usr/share/taoci/taoci-tools-helper.deb"
dpkg-deb --root-owner-group --build "$HERE/../deb/taoci-tuning" "$INC/usr/share/taoci/taoci-tuning.deb"
# Taoci kernel: local builds (kernel/build-kernel.sh output) when TAOCI_KERNEL_DEBS is set, else the Taoci archive
rm -rf "$HERE/config/packages.chroot"
if [ -n "${TAOCI_KERNEL_DEBS:-}" ]; then
  mkdir -p "$HERE/config/packages.chroot"
  ls "$TAOCI_KERNEL_DEBS"/linux-image-*.deb >/dev/null || { echo "no linux-image debs in $TAOCI_KERNEL_DEBS" >&2; exit 1; }
  cp "$TAOCI_KERNEL_DEBS"/linux-image-*.deb "$TAOCI_KERNEL_DEBS"/linux-headers-*.deb "$HERE/config/packages.chroot/"
  echo "== Taoci kernel from $TAOCI_KERNEL_DEBS: $(cd "$HERE/config/packages.chroot" && ls | tr '\n' ' ')"
  echo "WARNING: a local kernel build is not signed with the Taoci MOK (taoci-apt CI signs published builds)." >&2
  echo "WARNING: with Secure Boot on, this image boots only its stock kernel entry. Test builds only." >&2
fi
# Secure Boot: the Taoci MOK certificate, for the installer (mokutil --import) and on the ISO (/EFI/taoci)
MOK="$HERE/../../../../kernel/mok/taoci-mok.der"
# (taoci-base ships the same certificate as /usr/share/taoci/taoci-mok.der; check-branding.sh compares them)
rm -rf "$HERE/config/includes.binary/EFI/taoci"
[ -f "$MOK" ] && install -Dm644 "$MOK" "$HERE/config/includes.binary/EFI/taoci/taoci-mok.der"
# The image is built from the Taoci release it ships (repo.taocilinux.org/taoci, suites from os-release's
# VERSION_ID): debootstrap checks that repository's Release with the binary keyring, live-build's chroot apt
# trusts the ASCII-armoured copy (config/archives/taoci.key.chroot).
KEYRING="$HERE/../deb/taoci-base/usr/share/keyrings/taoci-archive-keyring.gpg"
mkdir -p "$HERE/config/archives"  # nothing else in it is tracked, so git does not create it
install -m644 "$KEYRING" "$HERE/config/taoci-archive-keyring.gpg"
gpg --batch --no-default-keyring --keyring "$KEYRING" --export --armor > "$HERE/config/archives/taoci.key.chroot"
grep -q "BEGIN PGP PUBLIC KEY BLOCK" "$HERE/config/archives/taoci.key.chroot" || { echo "could not export the Taoci archive key" >&2; exit 1; }
sed -n 's/^VERSION_ID=//p' "$HERE/../deb/taoci-base/usr/lib/os-release" > "$HERE/config/taoci-release"
echo "== Taoci release $(cat "$HERE/config/taoci-release")"

echo "== Taoci apps: all of $LOCAL_SRC (build-all.sh installs only Taoci apps there; ~26 MB)"
rsync -a --exclude 'bin/fede-*' --exclude 'include' --exclude '*.la' --exclude 'share/man' "$LOCAL_SRC/" "$INC/usr/local/"

echo "== Glaze session: binaries from $GLAZE_SRC/bin, data from the repo checkout $GLAZE_REPO"
mkdir -p "$INC/usr/local/bin" "$INC/usr/local/share/wayland-sessions" "$INC/usr/local/share/applications" "$INC/usr/local/share/glaze"
for b in glaze glaze-service glaze-session glaze-compositor glaze-shell glaze-settings; do
  found=""
  for d in "$GLAZE_SRC/bin" "$GLAZE_REPO/target/release" "$GLAZE_REPO/apps/$b/target/release"; do
    [ -x "$d/$b" ] && { found="$d/$b"; break; }
  done
  [ -n "$found" ] || { echo "binary $b not found (looked in $GLAZE_SRC/bin and the release target dirs of $GLAZE_REPO)" >&2; exit 1; }
  install -m 0755 "$found" "$INC/usr/local/bin/$b"
done
[ -x "$GLAZE_REPO/target/release/glaze-toplevel-ctl" ] && install -m 0755 "$GLAZE_REPO/target/release/glaze-toplevel-ctl" "$INC/usr/local/bin/" || true
cp -a "$GLAZE_REPO/themes" "$INC/usr/local/share/glaze/themes"
cp -a "$GLAZE_REPO/assets" "$INC/usr/local/share/glaze/assets"
cat > "$INC/usr/local/share/wayland-sessions/glaze.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Glaze
Comment=Glaze Desktop
Exec=/usr/local/bin/glaze-session run
TryExec=/usr/local/bin/glaze-session
DesktopNames=Glaze
EOF
cat > "$INC/usr/local/share/applications/glaze-settings.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Glaze Settings
Comment=Configure Glaze Desktop
Exec=/usr/local/bin/glaze-settings
TryExec=/usr/local/bin/glaze-settings
Icon=glaze-mark
Terminal=false
Categories=Settings;DesktopSettings;
Keywords=glaze;settings;appearance;panel;
EOF
install -m 0644 "$GLAZE_REPO/packaging/sway/sway.conf" "$INC/etc/skel/.config/glaze/sway.conf"
# fastfetch/mime/theme env etc. already live in config/includes.chroot (tracked)

echo "== Plymouth theme"
cp -a "$HERE/../plymouth/taoci" "$INC/usr/share/plymouth/themes/"

echo "== staged size"; du -sh "$INC/usr/local" "$INC/usr/share/plymouth" "$INC/etc/skel"
