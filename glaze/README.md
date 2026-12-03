# Glaze

A native Fedora Wayland desktop environment for `x86_64` and `aarch64`.
Windows 2000 desktop structure, rebuilt as a modern restrained claymorphic UI.

Rust core, GTK4 shell (`gtk4-layer-shell`), staged compositor (Sway → Smithay).
No Electron, no HTML, no theme packs.

## Layout

```
crates/glaze-common/       theme tokens, config, models, IPC protocol
crates/glaze-service/      app registry, search, launch, notifications/tray, control socket
crates/glaze-session/      session environment, component supervisor, session restore
crates/glaze-compositor/   native Smithay compositor + window-management policy
crates/glaze-backend/      compositor backends (Sway IPC, wlr-foreign-toplevel)
crates/glaze-shell-core/   GTK-free shell logic (launcher, panel, taskbar, tray, status feed)
crates/glaze-cli/          the `glaze` CLI
crates/glaze-desktop/      desktop icons, grid, context menus
crates/glaze-wm/           snapping, tiling, workspaces, keybindings
crates/glaze-state/        recents and frecency
crates/glaze-cache/        registry cache
crates/glaze-i18n/         locale detection and catalogues
crates/glaze-a11y/         accessibility descriptors and contrast audit
crates/glaze-power/        session/power actions with confirmation
apps/glaze-shell/          the panel (own workspace: needs system GTK4)
apps/glaze-settings/       settings app (own workspace)
packaging/fedora/         RPM spec and the opt-in Wayland session entry
scripts/                  bootstrap, build, test, run-nested, install-session
docs/                     architecture, visual spec, testing, man pages, ADRs
```

## Build and run

```bash
./scripts/build.sh --release    # workspace and GTK apps on Debian
./scripts/test.sh               # fmt, clippy and tests
./scripts/run-nested.sh         # panel and launcher in a nested window
```

Portable crates build and test anywhere: `cargo test --workspace`.

## Current desktop

The default desktop uses the full-width Glaze taskbar and two-pane Start menu. Default Start tiles and taskbar pins prefer installed Taoci apps. Custom app pins and tile groups are stored in the user's Glaze configuration and state.

On the Debian ARM64 development VM, `scripts/vm/sync-build.sh` uses `~/glaze`. Run `scripts/vm/m4-build.sh --release` to build and deploy that same checkout for the separate tty2 compositor session. The VM has been used to exercise the shell on Sway and Glaze's DRM compositor. See `PROJECT_STATUS.md` for test details.

## Docs

`GLAZE.md` (specification) · `GOAL.md` · `AGENTS.md` · `docs/architecture.md` ·
`docs/visual-spec.md` · `docs/testing.md` · `docs/adr/`

## License

MIT OR Apache-2.0. Original artwork only; Windows 2000 is a structural
reference, not an asset source.
