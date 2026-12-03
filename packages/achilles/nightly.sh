#!/bin/bash
# Cron job on the build host: rebuild the aupl and ah packages when
# achillesorg/AUPL or achillesorg/AchillesHub get a new commit or tag on main,
# then stage them as package set achilles (served at https://iso.taocilinux.org/extras/achilles/).
# taocilinux/taoci-apt's publish workflow imports the staged packages.
#   crontab:  40 * * * * $HOME/taoci-distro/packages/achilles/nightly.sh >> $HOME/taoci-extras.log 2>&1
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
S="${TAOCI_XSTATE:-$HOME/taoci-extras}"
mkdir -p "$S"; exec 9>"$S/.lock"; flock -n 9 || exit 0
git -C "$HERE" pull -q --ff-only 2>/dev/null || true
want="$(for r in AUPL AchillesHub; do git ls-remote https://github.com/achillesorg/$r.git HEAD 'refs/tags/*'; done | sort | sha256sum | cut -c1-16)"
[ "$want" = "$(cat "$S/state" 2>/dev/null)" ] && exit 0
echo "$(date -Is) sources changed ($want): building"
rm -rf "$S/out"; "$HERE/build-debs.sh" "$S/out"
(cd "$S/out" && sha256sum -c --quiet SHA256SUMS)
# A package whose version did not change keeps the bytes already staged: the APT
# repo must never carry two different files under one name.
staged="${EXTRAS_ROOT:-/srv/iso/extras}/achilles"
for d in "$S"/out/*.deb; do
  [ -f "$staged/${d##*/}" ] && cp -p "$staged/${d##*/}" "$d"
done
(cd "$S/out" && sha256sum *.deb > SHA256SUMS)
"$HERE/../stage-set.sh" achilles "$S/out"
echo "$want" > "$S/state"
