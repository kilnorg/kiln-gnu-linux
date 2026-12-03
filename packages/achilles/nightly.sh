#!/bin/bash
# Cron job on the build host: rebuild the aupl and ah packages when
# achillesorg/AUPL or achillesorg/AchillesHub get a new commit or tag on main,
# then stage them at $STAGE (served at https://iso.taocilinux.org/extras/achilles/).
# taocilinux/taoci-apt's publish workflow imports the staged packages.
#   crontab:  40 * * * * $HOME/taoci-distro/packages/achilles/nightly.sh >> $HOME/taoci-extras.log 2>&1
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
S="${TAOCI_XSTATE:-$HOME/taoci-extras}"; STAGE="${TAOCI_XSTAGE:-/srv/iso/extras/achilles}"
mkdir -p "$S"; exec 9>"$S/.lock"; flock -n 9 || exit 0
git -C "$HERE" pull -q --ff-only 2>/dev/null || true
want="$(for r in AUPL AchillesHub; do git ls-remote https://github.com/achillesorg/$r.git HEAD 'refs/tags/*'; done | sort | sha256sum | cut -c1-16)"
[ "$want" = "$(cat "$S/state" 2>/dev/null)" ] && exit 0
echo "$(date -Is) sources changed ($want): building"
rm -rf "$S/out"; "$HERE/build-debs.sh" "$S/out"
(cd "$S/out" && sha256sum -c --quiet SHA256SUMS)
mkdir -p "$(dirname "$STAGE")"; rm -rf "$STAGE.new"; cp -r "$S/out" "$STAGE.new"
rm -rf "$STAGE.old"; [ -d "$STAGE" ] && mv "$STAGE" "$STAGE.old"; mv "$STAGE.new" "$STAGE"; rm -rf "$STAGE.old"
echo "$want" > "$S/state"; echo "$(date -Is) staged: $(ls "$STAGE" | tr '\n' ' ')"
