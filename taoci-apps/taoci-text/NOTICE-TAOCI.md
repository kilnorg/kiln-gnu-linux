# Taoci Text

Taoci Text is the text editor of Taoci GNU/Linux. It is a **derivative (fork) of GNOME Text Editor**
(https://gitlab.gnome.org/GNOME/gnome-text-editor), tag `48.3`
(commit `6f40f0bf2d443471ecc0267e8e87d202b6d1ff6c`), the version packaged by Debian 13 (trixie).

Licence: GPL-3.0-or-later (see `COPYING`); upstream copyright headers are kept. "GNOME" is credited as the base project only.

## Changes against upstream

- Renamed: binary `taoci-text`, app id `org.taoci.Text` (GSettings schema and path, resource path, D-Bus service,
  desktop file with `StartupWMClass=org.taoci.Text`, icon). Product name "Taoci Text"; About dialog says
  "Taoci GNU/Linux", "Based on GNOME Text Editor 48.3". Applied by `../tools/rebrand-gnome.py` then `../tools/patch-text.py`.
- `src/taoci-theme-adw.c` (shared with the other libadwaita Taoci apps): loads `taoci-light.css`/`taoci-dark.css`
  (generated from `../theme/adw.css.in`, overriding libadwaita named colours) following AdwStyleManager dark.
- GtkSourceView schemes `taoci` and `taoci-dark` (`data/styles/`, from `../tools/gen-sourceview.py`), default scheme `taoci`.
- The upstream help pages and the old metainfo are not shipped (metainfo replaced by a minimal one).
- Build: `meson setup build --prefix=/usr/local -Dwerror=false`; see `../build-all.sh`.
