#!/bin/sh
# One-time, maintainer only: create the Taoci Secure Boot MOK (Machine Owner Key).
# Run it on your own machine, never on the build host or another shared machine.
#
#   kernel/mok/gen-mok.sh
#
# 1. Generates an RSA-2048 key and a 10-year self-signed code-signing certificate
#    in ~/.taoci-mok/ (mode 0700). Back that folder up offline: losing the key means
#    every user re-enrolls a new one.
# 2. Stores key and certificate as the MOK_KEY / MOK_CERT secrets of
#    taocilinux/taoci-apt, where CI signs vmlinuz (sbsign) before publishing.
# 3. Copies the public certificate to kernel/mok/taoci-mok.{crt,der}: commit those.
#    The installer enrolls taoci-mok.der with mokutil; the ISO carries it in /EFI/taoci/.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
dir="$HOME/.taoci-mok"
command -v openssl >/dev/null || { echo "openssl missing" >&2; exit 1; }
command -v gh >/dev/null || { echo "gh (GitHub CLI) missing" >&2; exit 1; }
[ -e "$dir/taoci-mok.crt" ] && { echo "$dir/taoci-mok.crt exists: refusing to replace an enrolled key" >&2; exit 1; }
# A key without a certificate is left over from a failed run: reuse it.
if [ -e "$dir/taoci-mok.key" ]; then set -- -key "$dir/taoci-mok.key"
else set -- -newkey rsa:2048 -keyout "$dir/taoci-mok.key"; fi
umask 077; mkdir -p "$dir"
openssl req -new -x509 "$@" -nodes -sha256 -days 3650 -subj "/CN=Taoci GNU\/Linux Secure Boot (MOK)/O=Taoci GNU\/Linux" \
  -addext "extendedKeyUsage=codeSigning,1.3.6.1.4.1.2312.16.1.2" -addext "basicConstraints=critical,CA:FALSE" \
  -out "$dir/taoci-mok.crt"
gh secret set MOK_KEY -R taocilinux/taoci-apt < "$dir/taoci-mok.key"
gh secret set MOK_CERT -R taocilinux/taoci-apt < "$dir/taoci-mok.crt"
umask 022
cp "$dir/taoci-mok.crt" "$here/taoci-mok.crt"
openssl x509 -in "$dir/taoci-mok.crt" -outform DER -out "$here/taoci-mok.der"
openssl x509 -in "$here/taoci-mok.crt" -noout -subject -fingerprint -sha256
echo "Done. Back up $dir offline, then commit kernel/mok/taoci-mok.crt and kernel/mok/taoci-mok.der."
