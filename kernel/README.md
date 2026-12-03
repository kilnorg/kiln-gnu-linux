# Taoci kernel

`linux-image-taoci` / `linux-headers-taoci`: Debian testing's (forky) linux source, with Debian's
patches and amd64 config, plus a short Taoci config fragment. Built on the build host in Docker,
signed in CI, published to the Taoci APT repository.

| Area | Setting |
|---|---|
| Responsiveness | `PREEMPT` (full, `PREEMPT_DYNAMIC` kept so `preempt=` still works), `HZ=1000`, EEVDF (mainline scheduler), autogroup |
| Network | BBR as default congestion control, `fq` as default qdisc |
| Low RAM | MGLRU on, zram module, zswap built in (zstd, off by default because Taoci swaps to zram) |
| Runtime side | package `taoci-tuning`: zram (zstd, ram/2 up to 8 GiB), `vm.*` for zram, MGLRU `min_ttl_ms=1000`, dirty-page caps, per-disk I/O scheduler |
| Drivers | headers package works with DKMS; every build is checked against `nvidia-kernel-dkms` and `broadcom-sta-dkms` from forky and is not published if either fails |

BORE is not applied: it is an out-of-tree patch that would have to be rebased for every Debian
upload. The scheduler is mainline EEVDF; `patches/series` is where a patch set would go.

## Files

- `config/taoci.config`: the fragment. The build fails if any line does not survive `olddefconfig`.
- `patches/series`: Taoci patches on top of Debian's (empty for now).
- `build-kernel.sh`: one build in Docker (`Dockerfile`, `debian:forky`): source, config, `make bindeb-pkg`,
  metapackages, DKMS check. `--source-version`, `--rev`, `--skip-dkms`.
- `publish-incoming.sh`: stages a build at `https://iso.taocilinux.org/kernel/<krel>_<pkgver>/` and
  writes `kernel/latest`.
- `nightly-kernel.sh`: cron entry. Rebuilds when forky's `linux` version or the fragment/patches change.
- `mok/gen-mok.sh`: one-time Secure Boot key setup, run by the maintainer on their own machine.

Versions: kernel release `<upstream>-<Debian revision>.<N>-taoci` (`7.3.6-1.1-taoci`, ending in the live-build flavour; every rebuild gets its own
`/lib/modules` and installs beside the running kernel), package version
`<upstream>-<Debian revision>+taoci<N>` (`7.3.6-1+taoci1`). N goes up when only Taoci's config changes.

## Signing and publishing

No signing key is on the build host.

1. Modules are signed during the build with a throwaway key made by the kernel build
   (`certs/signing_key.pem`); its private half is deleted with the container.
2. The build host publishes the unsigned packages to `iso.taocilinux.org/kernel/`.
3. `taocilinux/taoci-apt`'s publish workflow (daily and on push) fetches `latest`, checks
   `SHA256SUMS`, signs `/boot/vmlinuz-*` with the Taoci MOK (`sbsign`, secrets `MOK_KEY`/`MOK_CERT`),
   repacks the image package and adds everything to the APT repository signed with `APT_SIGNING_KEY`.

## Secure Boot: MOK enrollment

The chain is Microsoft-signed `shim` → Debian-signed GRUB → kernel signed with the Taoci MOK.
shim only trusts the Taoci kernel after the Taoci certificate (`mok/taoci-mok.der`) is enrolled:

- **Fallback:** amd64 images also ship Debian's signed `linux-image-amd64`. The Taoci kernel is the
  default; Debian's is in the live boot menu ("Other kernels") and under GRUB's "Advanced options", so a
  machine with Secure Boot on always has an entry that boots.
- **Installed system:** only when `mokutil --sb-state` says Secure Boot is on, the installer queues
  the certificate (`mokutil --import`) with the one-time password `taoci`. The installer's Secure Boot
  page (after the summary) and its last slide show the password and the steps. On the next boot,
  shim's blue MokManager screen asks for it once ("Enroll MOK"). Until the key is enrolled, GRUB's
  default is the Debian kernel (`/usr/lib/taoci/kernel-default`, run after install, at every boot and
  after every kernel install; the choice lives in `/etc/taoci/kernel`: auto, taoci or stock). Missed the
  screen: run `taoci kernel enroll` and restart.
- **Moving an existing system to the Taoci kernel:** `taoci kernel taoci` installs it (and its
  headers when DKMS is in use). With Secure Boot on and the key not enrolled, it queues the key and keeps
  the Debian kernel as the default until the key is in. `taoci kernel stock` makes the Debian kernel the
  default again. Nothing pulls in the Taoci kernel by itself (no package recommends it).
- **Live ISO with Secure Boot on:** pick the Debian kernel entry, or enroll
  `/EFI/taoci/taoci-mok.der` with MokManager's "Enroll key from disk".
- **DKMS modules (NVIDIA, Broadcom):** Debian's `dkms` signs them with a local key
  (`/var/lib/dkms/mok.key`) and asks for it to be enrolled the same way. The Taoci kernel trusts
  enrolled MOK keys for modules (`INTEGRITY_MACHINE_KEYRING`).

Until `mok/gen-mok.sh` has been run, CI skips the kernel with a warning and Secure Boot has to be off.

## In the ISO

`auto/config` uses `--linux-flavours "taoci amd64"` on amd64, so live-build installs
`linux-image-taoci`/`linux-headers-taoci` from the Taoci archive and Debian's signed
`linux-image-amd64`/`linux-headers-amd64` as the Secure Boot fallback. To bake in a local build instead (before it is published):

```bash
TAOCI_KERNEL_DEBS=/srv/mirrors/build/kernel/out/7.3.6-1.1-taoci_7.3.6-1+taoci1 build/x86/build-iso.sh
```

`TAOCI_KERNEL=stock` builds with Debian's `linux-image-amd64` only. A local build is not MOK-signed
(CI signs published builds; `stage.sh` warns): with Secure Boot on, such an image boots only the
Debian kernel entry.

Staging: `publish-incoming.sh` signs `SHA256SUMS` with the build host's OpenSSH key
(`~/.taoci-stage-key`, namespace `taoci-stage`); taoci-apt CI verifies it against the pinned key.
