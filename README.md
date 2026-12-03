<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/taoci/taoci-brush-lockup-full-on-dark.svg">
  <img src="brand/taoci/taoci-brush-lockup-full.svg" alt="Taoci GNU/Linux" width="400">
</picture>
</p>

# Taoci GNU/Linux

Taoci GNU/Linux is a rolling distribution based on Debian testing (forky). It
ships its own kernel (`linux-image-taoci`, tuned for responsiveness and low
memory), its own desktop environment, **[Glaze](https://github.com/taocilinux/GlazeDE)**,
a Btrfs + Snapper installer default, its own system tools, and the Taoci APT
repository (`https://repo.taocilinux.org/apt`) layered over Debian testing.
`taoci-base` carries the release identity, APT sources and pins.

| Directory | What it is |
|---|---|
| [`glaze/`](glaze/) | Bundled GlazeDE desktop source (Rust): compositor, shell, settings, session. Standalone upstream: **[GlazeDE](https://github.com/taocilinux/GlazeDE)**. MIT or Apache-2.0. |
| `taoci-apps/` | Themed forks of essential apps (Files, Terminal, Text, Calculator, Monitor, Viewer) and the Taoci Store. Each keeps its upstream licence (GPL). |
| `brand/` | Logo kit, wallpapers and generators. |
| `glaze/packaging/taocilinux/deb/taoci-base/` | Taoci release identity and Glaze desktop defaults, built as `taoci-base`. |
| `glaze/packaging/taocilinux/image/` | live-build recipe for the live ISO. |
| `build/` | Build scripts for the x86_64 live ISO (see below). |

Status: early beta. Developed and tested on aarch64 in QEMU. The x86_64 build has not been tested on real hardware yet.

## Desktop source and release snapshot

The sibling `glaze/` development checkout is the source for the desktop. This repository stages a checked-in copy under `glaze/` for self-contained ISO builds. Make desktop changes in the development checkout, then run `python3 build/sync-desktop.py` to check for drift or add `--apply` to refresh the snapshot. The command reports independent edits in the release copy for review. The release-specific ISO recipe and app sources live in this repository.

## Build the live ISO (x86_64)

See `build/README.md`.

## Maintained by taocilinux

Taoci is developed by the [taocilinux](https://github.com/taocilinux) GitHub organisation, which also hosts related projects.

## GlazeDE development

GlazeDE has its own [source repository](https://github.com/taocilinux/GlazeDE) with the complete desktop environment, documentation and CI. Taoci retains the bundled `glaze/` directory for build compatibility; the two repositories do not automatically synchronise changes.
