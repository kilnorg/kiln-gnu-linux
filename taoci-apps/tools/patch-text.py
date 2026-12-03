#!/usr/bin/env python3
"""Taoci Text patches on a rebranded gnome-text-editor 48.3 tree (run in tree root)."""
import re
def sub(p, a, b, n=1):
    t = open(p).read(); assert a in t, (p, a); open(p, 'w').write(t.replace(a, b, n))
sub('src/editor-application.c', 'editor_application_startup (GApplication *application)\n{', 'editor_application_startup (GApplication *application)\n{\n  extern void taoci_theme_init (void);')
sub('src/editor-application.c', '  EditorApplication *self = (EditorApplication *)application;\n  GtkSourceStyleSchemeManager *schemes;', '  EditorApplication *self = (EditorApplication *)application;\n  GtkSourceStyleSchemeManager *schemes;', 1)
t = open('src/editor-application.c').read()
i = t.index('editor_application_startup (GApplication *application)')
j = t.index('G_APPLICATION_CLASS (editor_application_parent_class)->startup', i)
t = t[:j] + 'taoci_theme_init ();\n  ' + t[j:]
open('src/editor-application.c', 'w').write(t)
sub('src/meson.build', "editor_sources = [\n", "editor_sources = [\n  'taoci-theme-adw.c',\n")
sub('src/meson.build', 'editor_c_args = []', "editor_c_args = ['-DTAOCI_THEME_DIR=\"@0@\"'.format(join_paths(get_option('prefix'), get_option('datadir'), 'taoci-text'))]")
sub('src/editor-application-actions.c', '"developer-name", _("The GNOME Project"),', '"developer-name", "Taoci GNU/Linux",\n                         "comments", _("Based on GNOME Text Editor 48.3 by the GNOME Project."),')
sub('src/editor-application-actions.c', '"version", PACKAGE_VERSION,', '"version", PACKAGE_VERSION "-taoci1",')
sub('data/org.taoci.Text.gschema.xml', "<default>'Adwaita'</default>", "<default>'taoci'</default>")
sub('data/meson.build', "gnome.compile_schemas(build_by_default: true)", "install_data(['taoci-light.css', 'taoci-dark.css'], install_dir: join_paths(get_option('datadir'), 'taoci-text'))\ninstall_data(['styles/taoci.xml', 'styles/taoci-dark.xml'], install_dir: join_paths(get_option('datadir'), 'gtksourceview-5', 'styles'))\ngnome.compile_schemas(build_by_default: true)")
t = open('data/org.taoci.Text.desktop.in.in').read().replace('Categories=GNOME;GTK;', 'Categories=GTK;')
if 'StartupWMClass' not in t: t = t.replace('[Desktop Entry]\n', '[Desktop Entry]\nStartupWMClass=@app_id@\n', 1)
open('data/org.taoci.Text.desktop.in.in', 'w').write(t)
open('data/org.taoci.Text.metainfo.xml.in.in', 'w').write('''<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>@app_id@</id>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>GPL-3.0-or-later</project_license>
  <name>Taoci Text</name>
  <summary>Edit text files</summary>
  <developer id="org.taoci"><name>Taoci GNU/Linux</name></developer>
  <description><p>Taoci Text is the text editor of Taoci GNU/Linux, a fork of GNOME Text Editor.</p></description>
  <launchable type="desktop-id">@app_id@.desktop</launchable>
  <content_rating type="oars-1.1"/>
  <provides><binary>taoci-text</binary></provides>
</component>
''')
