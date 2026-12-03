# Integration proposals for the lead (Glaze repo not touched)

## Default pinned apps (`panel.default_pins` / `launcher.pinned`)
Use desktop ids: `org.taoci.Files.desktop`, `org.taoci.Terminal.desktop`, (browser), `org.taoci.Text.desktop`.
Windows group with their launcher because the Wayland app id equals the desktop file id without `.desktop`
(`org.taoci.Files`, `org.taoci.Terminal`, `org.taoci.Text`) and `StartupWMClass` is set to the same value.
Taoci Terminal client windows use app id `org.taoci.Terminal.client`.

## Default apps
Merge `taoci-apps/etc/xdg/mimeapps.list` into `/etc/xdg/mimeapps.list` (replaces thunar.desktop and org.gnome.TextEditor.desktop).
Glaze Settings > Default apps should list the `org.taoci.*` desktop files.

## Colour scheme hooks
- Terminal: `glaze-colour-scheme` calls `taoci-terminal-scheme dark|light` (done by the lead).
- GTK3/libadwaita Taoci apps follow gsettings `color-scheme` live, no hook needed.

## Packaging
- `taoci-apps/build-all.sh` builds everything into /usr/local. Install `/usr/local/share/icons/Taoci` (icon theme) first.
- Terminal needs Debian `foot-terminfo`. Files re-uses Debian's thunar archive plugin via a symlink in /usr/local/lib/thunarx-3.
- Remove Debian's `thunar`, `foot`, `gnome-text-editor`... from packages.list once the Taoci apps are the defaults (or keep them hidden: `NoDisplay=true` override).
