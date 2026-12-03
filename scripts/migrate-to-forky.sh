#!/bin/sh
# Move a Taoci GNU/Linux system installed on Debian 13 (trixie) to Debian testing (forky), the base from
# taoci-base 26.11-13 on (ADR-0009). Rewrites Debian's APT sources from trixie to forky (trixie-security
# becomes forky-security, trixie-updates and trixie-backports are dropped), points the Taoci repository at
# forky, then upgrades. Take a backup or snapshot first: this is a major upgrade.
#   sudo sh migrate-to-forky.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "run as root (sudo sh $0)" >&2; exit 1; }
. /etc/os-release
grep -rqs '\btrixie\b' /etc/apt/sources.list /etc/apt/sources.list.d/ ||
  { echo "no trixie entries in /etc/apt: nothing to migrate"; exit 0; }
printf 'Move this system from Debian 13 (trixie) to Debian testing (forky)? [y/N] '; read -r a
case "$a" in y|Y) ;; *) exit 0 ;; esac
stamp=$(date +%Y%m%d-%H%M%S)
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
  [ -f "$f" ] && grep -qs '\btrixie' "$f" || continue
  cp -p "$f" "$f.before-forky-$stamp"
  # one-line format: drop -updates/-backports lines; deb822: drop those words from Suites:
  sed -i -E '/^[[:space:]]*deb(-src)?[[:space:]].*[[:space:]]trixie-(updates|backports)[[:space:]]/d;
             /^Suites:/s/[[:space:]]trixie-(updates|backports)\b//g;
             s/\btrixie-security\b/forky-security/g; s/\btrixie\b/forky/g' "$f"
  echo "updated $f (backup: $f.before-forky-$stamp)"
done
apt-get update
apt-get -y install taoci-base
apt-get -y full-upgrade
echo "Done. Restart to finish moving to Debian testing (forky)."
