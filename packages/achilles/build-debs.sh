#!/usr/bin/env bash
# Build Taoci APT packages for two AchillesOrg projects that have no releases:
#   aupl  (amd64) - AUPL compiler, achillesorg/AUPL, bootstrapped from its stage0 seed
#                   and checked: stage0 == stage1 == stage2, language test suite passes
#   ah    (all)   - AchillesHub command-line client and TUI only (achillesorg/AchillesHub,
#                   achilleshub/ah_cli.py + ah_tui.py, stdlib Python); not the server
#
#   packages/achilles/build-debs.sh [OUTDIR]       (default ./out-achilles)
#
# Runs in Docker (debian:forky). Version: the newest tag if HEAD is at or past it
# (<tag>+git<UTC commit time>.<sha> when past), otherwise <base>~git<time>.<sha>
# (base: AUPL 0, ah its __version__), so a later tag always sorts higher.
# Environment: AUPL_REF, AH_REF (git refs, default main), TAOCI_DOCKER.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "${1:-}" != --in-container ]; then
  OUT="$(mkdir -p "${1:-out-achilles}" && cd "${1:-out-achilles}" && pwd)"
  "${TAOCI_DOCKER:-docker}" run --rm --platform linux/amd64 -v "$HERE":/pkg:ro -v "$OUT":/out \
    -e AUPL_REF="${AUPL_REF:-main}" -e AH_REF="${AH_REF:-main}" -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
    debian:forky bash /pkg/build-debs.sh --in-container
  exit 0
fi
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq && apt-get install -y -qq --no-install-recommends git perl ca-certificates python3 >/dev/null
W=/tmp/w; rm -rf "$W"; mkdir -p "$W"; cd "$W"
git clone -q https://github.com/achillesorg/AUPL.git aupl && git -C aupl checkout -q "$AUPL_REF"
git clone -q https://github.com/achillesorg/AchillesHub.git hub && git -C hub checkout -q "$AH_REF"
version() { # repo base
  local r="$1" base="$2" t when sha
  when="$(TZ=UTC git -C "$r" log -1 --date=format-local:%Y%m%d%H%M --format=%cd)"
  sha="$(git -C "$r" rev-parse --short=7 HEAD)"
  if t="$(git -C "$r" describe --tags --abbrev=0 2>/dev/null)"; then
    t="${t#v}"
    if [ "$(git -C "$r" rev-list -n1 "v$t" 2>/dev/null || git -C "$r" rev-list -n1 "$t")" = "$(git -C "$r" rev-parse HEAD)" ]; then
      echo "$t"; return; fi
    dpkg --compare-versions "$t" ge "$base" && { echo "${t}+git${when}.${sha}"; return; }
  fi
  echo "${base}~git${when}.${sha}"
}
mkpkg() { # dir name version arch depends description(first line) long
  local d="$1"; mkdir -p "$d/DEBIAN"
  cat > "$d/DEBIAN/control" <<CTL
Package: $2
Version: $3
Architecture: $4
Section: devel
Priority: optional
Maintainer: Taoci GNU/Linux <packages@taocilinux.org>
${5:+Depends: $5
}Homepage: $8
Description: $6
$7
CTL
  dpkg-deb --root-owner-group -Zxz --build "$d" "/out/${2}_${3}_${4}.deb" >/dev/null
  echo "built ${2}_${3}_${4}.deb"
}
rm -f /out/*.deb /out/SHA256SUMS

# ---- aupl
( cd aupl
  sh bootstrap/seed.sh auplc-stage0 >/dev/null
  ./auplc-stage0 compiler/auplc.aupl auplc-stage1
  ./auplc-stage1 compiler/auplc.aupl auplc-stage2
  cmp auplc-stage0 auplc-stage1 && cmp auplc-stage1 auplc-stage2
  ./auplc-stage2 tests/suite.aupl suite-bin && ./suite-bin >/dev/null )
V="$(version aupl 0)"; D="$W/deb-aupl"
install -Dm755 aupl/auplc-stage2 "$D/usr/bin/aupl"; ln -s aupl "$D/usr/bin/auplc"
[ -f aupl/man/aupl.1 ] && { install -Dm644 aupl/man/aupl.1 "$D/usr/share/man/man1/aupl.1"; gzip -9n "$D/usr/share/man/man1/aupl.1"; ln -s aupl.1.gz "$D/usr/share/man/man1/auplc.1.gz"; }
install -Dm644 aupl/LICENSE "$D/usr/share/doc/aupl/copyright"
mkpkg "$D" aupl "$V" amd64 "" "Achilles Universal Programming Language compiler" \
" Self-hosting, natively compiled systems language (AchillesOrg). The
 compiler emits static x86-64 Linux ELF and arm64 macOS executables with
 no assembler, linker or runtime. Built from the raw machine-code stage0
 seed and verified to reproduce itself byte for byte." https://github.com/achillesorg/AUPL

# ---- ah (client only)
base="$(sed -n 's/^__version__ = "\(.*\)"/\1/p' hub/achilleshub/__init__.py)"
V="$(version hub "${base:-0}")"; D="$W/deb-ah"; L="$D/usr/share/ah/achilleshub"
install -d "$L"; printf '"""AchillesHub terminal client (ah), packaged without the server."""\n\n__version__ = "%s"\n' "${base:-0}" > "$L/__init__.py"
install -m644 hub/achilleshub/ah_cli.py hub/achilleshub/ah_tui.py "$L/"
grep -hoE '^\s*from \.[a-z_]+ import|^\s*from \. import [a-z_]+' "$L"/ah_*.py | grep -vE '\.ah_(cli|tui) import|from \. import __version__' \
  && { echo "ah imports more of achilleshub than the client modules" >&2; exit 1; } || true
install -Dm755 /dev/stdin "$D/usr/bin/ah" <<'SH'
#!/usr/bin/python3
import sys
sys.path.insert(0, "/usr/share/ah")
from achilleshub.ah_cli import main
sys.exit(main())
SH
ln -s ah "$D/usr/bin/achhub"
install -Dm644 hub/LICENSE "$D/usr/share/doc/ah/copyright"
PYTHONPATH="$D/usr/share/ah" python3 -c 'import achilleshub.ah_cli, achilleshub.ah_tui'
python3 "$D/usr/bin/ah" --help >/dev/null 2>&1 || PYTHONPATH="$D/usr/share/ah" python3 -c 'from achilleshub.ah_cli import main; import sys; sys.argv=["ah","--help"]; main()' >/dev/null
mkpkg "$D" ah "$V" all "python3 (>= 3.10), git" "AchillesHub command-line client (ah)" \
" GitHub-CLI-style client and curses TUI for AchillesHub forges: browse
 repositories and language bars, clone, manage issues. Commands: ah,
 achhub. Configuration in ~/.config/achilleshub/cli.json; the default
 host is https://hub.mandrusia.tech." https://github.com/achillesorg/AchillesHub
( cd /out && sha256sum -- *.deb > SHA256SUMS )
printf 'aupl %s\nah %s\n' "$(git -C aupl rev-parse HEAD)" "$(git -C hub rev-parse HEAD)" > /out/SOURCES
chown -R "$HOST_UID:$HOST_GID" /out
