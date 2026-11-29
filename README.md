# Kiln GNU/Linux

Kiln GNU/Linux 26.11 is a Debian 13 derivative with its own desktop
environment, **[Glaze](https://github.com/kilnorg/GlazeDE)**. The
`kiln-base` package provides the Kiln GNU/Linux release identity and desktop
portal defaults. Debian supplies the kernel, system packages and security updates.

| Directory | What it is |
|---|---|
| [`glaze/`](glaze/) | Bundled GlazeDE desktop source (Rust): compositor, shell, settings, session. Standalone upstream: **[GlazeDE](https://github.com/kilnorg/GlazeDE)**. MIT or Apache-2.0. |
| `kiln-apps/` | Themed forks of essential apps (Files, Terminal, Text, Calculator, Monitor, Viewer) and the Kiln Store. Each keeps its upstream licence (GPL). |
| `brand/` | Logo kit, wallpapers and generators. |
| `glaze/packaging/kilnlinux/deb/kiln-base/` | Kiln release identity and Glaze desktop defaults, built as `kiln-base`. |
| `glaze/packaging/kilnlinux/image/` | live-build recipe for the live ISO. |
| `build/` | Build scripts for the x86_64 live ISO (see below). |

Status: early beta. Developed and tested on aarch64 in QEMU. The x86_64 build has not been tested on real hardware yet.

## Desktop source and release snapshot

The sibling `glaze/` development checkout is the source for the desktop. This repository stages a checked-in copy under `glaze/` for self-contained ISO builds. Make desktop changes in the development checkout, then run `python3 build/sync-desktop.py` to check for drift or add `--apply` to refresh the snapshot. The command reports independent edits in the release copy for review. The release-specific ISO recipe and app sources live in this repository.

## Build the live ISO (x86_64)

See `build/README.md`.

## Maintained by kilnorg

Kiln is developed by the [kilnorg](https://github.com/kilnorg) GitHub organisation, which also hosts related projects.

## GlazeDE development

GlazeDE has its own [source repository](https://github.com/kilnorg/GlazeDE) with the complete desktop environment, documentation and CI. Kiln retains the bundled `glaze/` directory for build compatibility; the two repositories do not automatically synchronise changes.
