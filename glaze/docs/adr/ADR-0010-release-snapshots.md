# ADR-0010: Taoci releases are frozen snapshots of Debian testing

Amends ADR-0009 (2026-12-04): the base stays Debian testing (forky), but installed systems no longer
follow it live.

## Decision

- **Releases:** Taoci ships numbered releases (`YY.MM`, first `26.12`). Each one is a snapshot of
  Debian testing on the day it is cut, merged with Taoci's packages (kernel, taoci-base, Glaze, extras),
  published at `https://repo.taocilinux.org/taoci` with suites `26.12` (frozen), `26.12-updates`
  (Taoci packages) and `26.12-security` (Debian security fixes), plus the alias `current*` for the newest
  release. Built with aptly on the build host; signed by taoci-apt CI. Details and the release procedure:
  taocilinux/taoci-infra `release/RELEASES.md`.
- **Only source:** `taoci-base` ships `/etc/apt/sources.list.d/taoci.sources` with the three release
  suites and nothing from Debian. The installer empties `/etc/apt/sources.list` and drops
  `debian.sources`. The ISO itself is built from the release it ships (live-build mirrors point at
  `/taoci`, debootstrap checks the Taoci key).
- **Security:** Debian has no security suite for testing for most of its cycle. The daily job takes
  each fix the Debian security tracker marks resolved in testing (newer than the release's version)
  from testing into `-security`, and all of `forky-security` once Debian publishes it.
  Unattended-upgrades applies `*-security` and `*-updates` from origin Taoci.
- **Version:** `/etc/os-release` `VERSION_ID` is the release (`26.12`); `VERSION_CODENAME` stays the
  Debian codename (`forky`) for third-party repositories. `taoci version` prints it;
  `taoci release-upgrade` moves to the release named by the signed `current` suite, after a Snapper
  snapshot.

## Why

Following testing live meant every install changed daily, with Debian's transitions and occasional
breakage, and no two Taoci systems matched. Frozen releases give a tested, reproducible system that
the ISO, the docs and bug reports can refer to by number, as Linux Mint and Pop!_OS do.

## Costs

The mirror holds ~100 GB (amd64 + arm64) on the build host and in R2. Security fixes taken from
testing can be newer upstream versions than the release's. A fix whose new version needs newer
libraries than the release has is held back by apt (nothing breaks) until someone adds those
libraries to `-security` by hand; the daily job does not follow dependencies.
