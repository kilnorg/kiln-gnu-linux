# ADR-0009: Debian testing base, Taoci kernel, Taoci repository

Supersedes the base-system parts of ADR-0006 and ADR-0008 (2026-12-03).

## Decision

Taoci GNU/Linux is a Debian-based distribution. It is no longer a respin of Debian 13.

- **Base:** Debian testing, codename `forky`. Live-build, the ISO builder container and the APT
  sources all use `forky` and `forky-security`; nothing references `trixie` or `sid`.
  `/etc/apt/preferences.d/taoci` (package `taoci-base`) blocks `unstable` and `experimental` (-1).
  Taoci's packages and Debian's compete at the default priority; Taoci builds carry a `taoci` version
  suffix, so the higher version wins and a newer Debian upload (a security fix) is never shadowed.
- **Existing trixie installs:** taoci-base from 26.11-13 goes to the forky suite only. Trixie systems
  keep 26.11-12 until they run `scripts/migrate-to-forky.sh`, which moves Debian's sources to forky.
- **Taoci repository:** `https://repo.taocilinux.org/apt`, suite `forky`, signed by the Taoci
  archive key (`taocilinux/taoci-apt` CI; the key never lives on the build host).
- **Kernel:** `linux-image-taoci`, built from Debian testing's linux source with a Taoci config
  (full preemption, 1000 Hz, BBR, MGLRU, zstd zswap), DKMS-tested against NVIDIA and Broadcom, and
  signed for Secure Boot with the Taoci MOK. See `kernel/README.md`.
- **Installer default:** Btrfs subvolumes with Snapper snapshots around every APT run and
  grub-btrfs boot entries.
- **Tools:** Taoci's own update, driver, welcome and snapshot/repair tools.
- `os-release` keeps `ID_LIKE=debian` and `VERSION_CODENAME=forky` so third-party repositories
  that key on the Debian codename still work.

## Consequences

- When Debian freezes and releases forky, Taoci moves to the next testing codename in a Taoci
  release (an update to `taoci-base`), not silently.
- Older design notes (`docs/design/*.md`, ADR-0006, ADR-0008) describe the earlier trixie plan;
  where they disagree with this ADR, this ADR wins.
