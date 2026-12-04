#!/bin/sh
# Move a Taoci GNU/Linux system installed on Debian 13 (trixie) to Debian testing (forky). Taoci is based
# on forky from taoci-base 26.11-13 on (ADR-0009); from 26.12 it installs from its own frozen release of forky
# on repo.taocilinux.org/taoci (ADR-0010), and the taoci-base installed at the end of this script disables
# the Debian archive entries itself. Only trixie systems need this script. Only the Debian archive (deb.debian.org, security.debian.org) and Taoci
# (repo.taocilinux.org) sources are rewritten: trixie becomes forky, trixie-security becomes forky-security,
# trixie-updates and trixie-backports are dropped. Third-party repositories are left alone. Backups go to
# /var/backups/taoci-forky-<date>/. Take a snapshot first: this is a major upgrade, and it asks before upgrading.
#   sudo sh migrate-to-forky.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "run as root (sudo sh $0)" >&2; exit 1; }
HOSTS='(deb|security)\\.debian\\.org|repo\\.taocilinux\\.org'

rewrite() {  # file -> stdout. One-line entries and deb822 stanzas whose URI is one of HOSTS; comments untouched.
  awk -v host="$HOSTS" '
    function tok(t) { return t == "trixie" ? "forky" : t == "trixie-security" ? "forky-security" : t }
    function flush(   i, j, n, t, out, hit, skip) {
      for (i = 1; i <= np; i++) if (P[i] ~ /^URIs:/ && P[i] ~ host) hit = 1
      for (i = 1; hit && i <= np; i++) if (P[i] ~ /^Suites:/) {
        n = split(P[i], t, /[ \t]+/); out = "Suites:"
        for (j = 2; j <= n; j++) if (t[j] != "" && t[j] !~ /^trixie-(updates|backports)$/) out = out " " tok(t[j])
        if (out == "Suites:") skip = 1; P[i] = out
      }
      for (i = 1; !skip && i <= np; i++) print P[i]
      np = 0
    }
    /^[ \t]*#/ && np == 0 { print; next }
    /^[ \t]*deb(-src)?[ \t]/ && np == 0 {
      if ($0 !~ host) { print; next }
      out = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^trixie-(updates|backports)$/) next; out = (i > 1 ? out " " : "") tok($i) }
      print out; next
    }
    /^[ \t]*$/ { flush(); print; next }
    { P[++np] = $0 }
    END { flush() }' "$1"
}

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
changed=""
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
  [ -f "$f" ] || continue
  out="$tmp/$(echo "$f" | tr / _)"
  rewrite "$f" > "$out"
  cmp -s "$f" "$out" || { changed="$changed $f"; diff -u "$f" "$out" || true; }
done
[ -n "$changed" ] || { echo "no trixie entries for Debian or Taoci in /etc/apt: nothing to migrate"; exit 0; }
printf 'Apply these changes and move to Debian testing (forky)? [y/N] '; read -r a
case "$a" in y|Y) ;; *) exit 0 ;; esac
bak=/var/backups/taoci-forky-$(date +%Y%m%d-%H%M%S)
mkdir -p "$bak"
for f in $changed; do
  cp -p "$f" "$bak/$(echo "$f" | tr / _)"
  cat "$tmp/$(echo "$f" | tr / _)" > "$f"
  echo "updated $f"
done
echo "backups: $bak"
apt-get update
apt-get install taoci-base
apt-get full-upgrade
echo "Done. Restart to finish moving to Debian testing (forky)."
