#!/bin/bash
# Cron job on the build host: rebuild the aupl and ah packages when achillesorg/AUPL or
# achillesorg/AchillesHub get a new release tag (untagged commits are never built),
# then stage them as package set achilles (served at https://iso.taocilinux.org/extras/achilles/).
# taocilinux/taoci-apt's publish workflow imports the staged packages.
#   crontab:  40 * * * * $HOME/taoci-achilles/packages/achilles/nightly.sh >> $HOME/taoci-extras.log 2>&1
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
S="${TAOCI_XSTATE:-$HOME/taoci-extras}"
mkdir -p "$S"; exec 9>"$S/.lock"; flock -n 9 || exit 0
git -C "$HERE" pull -q --ff-only 2>/dev/null || true
want="$(for r in AUPL AchillesHub; do git ls-remote --tags https://github.com/achillesorg/$r.git; done | sort | sha256sum | cut -c1-16)"
[ "$want" = "$(cat "$S/state" 2>/dev/null)" ] && exit 0
echo "$(date -Is) sources changed ($want): building"
rm -rf "$S/out"; "$HERE/build-debs.sh" "$S/out"
(cd "$S/out" && sha256sum -c --quiet SHA256SUMS)
# A package whose version did not change keeps the bytes already staged: the APT
# repo must never carry two different files under one name. A project with no new
# build keeps its staged package (stage-set.sh replaces the whole set).
staged="${EXTRAS_ROOT:-/srv/iso/extras}/achilles"
ls "$S"/out/*.deb >/dev/null 2>&1 || { echo "$(date -Is) no release tags: nothing staged"; echo "$want" > "$S/state"; exit 0; }
for d in "$S"/out/*.deb; do
  [ -f "$staged/${d##*/}" ] && cp -p "$staged/${d##*/}" "$d"
done
for d in "$staged"/*.deb; do
  [ -f "$d" ] || continue
  p="${d##*/}"; p="${p%%_*}"
  ls "$S"/out/"${p}"_*.deb >/dev/null 2>&1 || cp -p "$d" "$S/out/"
done
(cd "$S/out" && sha256sum *.deb > SHA256SUMS)
"$HERE/../stage-set.sh" achilles "$S/out"
echo "$want" > "$S/state"
