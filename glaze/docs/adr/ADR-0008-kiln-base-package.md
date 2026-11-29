# ADR-0008 — Kiln base package

## Decision

Kiln GNU/Linux 26.11 is a Debian 13 derivative. The image keeps Debian's kernel,
APT packages and security sources. Kiln owns its release identity and Glaze
desktop defaults through the architecture-independent `kiln-base` package.
The live-image builder installs the same package for arm64 and amd64. The
installer copies it as part of the image's installed package set.

The package supplies `ID=kiln`, `VERSION_ID=26.11` and `ID_LIKE=debian` in
`/etc/os-release`. Kiln sets its own release number.
`dpkg-divert` keeps Debian's file available for upgrades and restores it when
`kiln-base` is removed. Debian's `/usr/lib/os-release` stays available during
package transitions. APT's Debian suite remains `trixie`.

Glaze publishes the display to systemd and D-Bus before requesting the desktop
portal. Kiln skips early systemd portal requests until a graphical display has
been exported. Both Glaze sessions use the GTK settings and file chooser
portals. The Sway profile also supplies screen capture through the wlroots
portal.

## Scope

The package ships on the image and can be installed on the Debian 13
development VM. APT continues to use Debian's signed upstream repositories
for base and security updates. Kiln packages are also published in the signed
APT repository `https://kiln.mandrusia.tech/kiln-apt` (source: `kilnorg/kiln-apt`, suite `trixie`, component `main`).
From 26.11-7, `kiln-base` ships that source (`/etc/apt/sources.list.d/kiln.sources`) and the archive key
(`/usr/share/keyrings/kiln-archive-keyring.gpg`), so installed systems receive `kiln-base` updates through APT.

## Base defaults (26.11-2)

`kiln-base` also carries the system defaults that make Kiln more than relabelled Debian. Each is a plain
config file, so removing the package or overriding the file in `/etc` restores Debian's behaviour.

- Compressed swap in RAM: `zram-generator.conf.d/50-kiln.conf` (half of memory, at most 8 GiB, zstd) and
  zram-tuned sysctls in `sysctl.d/60-kiln-zram.conf`. Requires `systemd-zram-generator`.
- Automatic Debian security updates: `apt.conf.d/20kiln-auto-upgrades` enables `unattended-upgrades`,
  which by default installs from the security origin only.
- Flathub as a system Flatpak remote: `/etc/flatpak/remotes.d/flathub.flatpakrepo` (the official file),
  added offline at first use with no network needed during the image build.
- Desktop responsiveness: `earlyoom` kills the biggest process before the system thrashes; the journal is capped at
  300 MB / 1 month (`journald.conf.d/50-kiln.conf`); stuck services get 15 s at shutdown and logout instead of 90 s
  (`system.conf.d` and `user.conf.d`).
- Plain-text logs: `rsyslog` receives everything journald forwards (Debian's default `ForwardToSyslog=yes`) and
  writes `/var/log/syslog`, `auth.log`, `kern.log` and others, rotated weekly for 4 weeks. `kiln logs [n]` shows them.
- Wi-Fi privacy: NetworkManager uses a stable random MAC per network (`NetworkManager/conf.d/50-kiln-privacy.conf`).
  Scan-time randomisation stays off as in Debian, because some drivers break with it.
- Daily Flatpak app updates: `kiln-flatpak-update.timer` (15 min after boot, then daily, randomised, idle I/O),
  enabled on first install only so an admin's `systemctl disable` survives upgrades.
- Faster boot: `NetworkManager-wait-online` is disabled (systemd preset and first-install postinst) so boot does
  not wait for the network; missed `apt-daily` and `apt-daily-upgrade` runs wait 20 minutes after boot instead of
  firing at login. `fstrim.timer` is enabled for weekly SSD trim.
- Smaller system: `dpkg.cfg.d/50-kiln-nodoc` stops man pages, info pages and package docs from being installed
  (copyright files stay). The image hook `0210-kiln-nodoc` removes the docs installed before `kiln-base`.
  Translations are kept.
- Firmware updates (`fwupd`, `kiln firmware`), package hints for unknown commands (`command-not-found`) and fast `locate` (`plocate`).
- `kiln` command: `kiln info` (fastfetch with the Kiln logo), `kiln version`, `kiln update` (APT and Flatpak),
  `kiln swap`, `kiln logs`, `kiln firmware`, `kiln clean` (unused packages, caches, old logs) and `kiln doctor` (disk, failed services, earlyoom,
  zram, pending updates, Flathub; exits non-zero when something needs attention). Bash completion included.

The image also installs CUPS with `cups-browsed` for driverless (IPP Everywhere) printing. The added packages are `Recommends`, so a minimal install can leave them out. The image lists them explicitly.
Verified in a Debian 13 arm64 container: install, `kiln` subcommands, the Flathub remote, the APT periodic
settings, zram unit generation, the merged journald and stop-timeout config, `kiln doctor` and clean removal. Not yet verified: zram active at boot, and an unattended
upgrade run, on a booted image.
