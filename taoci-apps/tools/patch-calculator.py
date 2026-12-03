#!/usr/bin/env python3
"""Taoci Calculator patches on a rebranded gnome-calculator 48.1 tree."""
def sub(p, a, b, n=1):
    t = open(p).read(); assert a in t, (p, a); open(p, 'w').write(t.replace(a, b, n))
sub('src/taoci-calculator.vala', 'application_name = _("Calculator"),', 'application_name = "Taoci Calculator",')
sub('src/taoci-calculator.vala', 'developer_name = _("The GNOME Project"),', 'developer_name = "Taoci GNU/Linux",\n            comments = _("Based on GNOME Calculator 48.1 by the GNOME Project."),')
sub('src/taoci-calculator.vala', 'version =  VERSION,', 'version =  VERSION + "-taoci1",')
sub('src/taoci-calculator.vala', 'current_window.set_title (_("Calculator"));', 'current_window.set_title ("Taoci Calculator");')
sub('src/taoci-calculator.vala', '        base.startup ();', '        base.startup ();\n        taoci_theme_init ();')
t = open('src/taoci-calculator.vala').read()
i = t.index('class Calculator')
t = t[:i] + '[CCode (cname = "taoci_theme_init", cheader_filename = "taoci-theme.h")]\nextern void taoci_theme_init ();\n\n' + t[i:]
open('src/taoci-calculator.vala', 'w').write(t)
open('src/taoci-theme.h', 'w').write('#pragma once\nvoid taoci_theme_init (void);\n')
sub('src/meson.build', "  'taoci-calculator.vala',", "  'taoci-calculator.vala',\n  'taoci-theme-adw.c',")
sub('src/meson.build', "gnome_calculator_c_flags = [", "gnome_calculator_c_flags = [\n  '-DTAOCI_THEME_DIR=\"@0@\"'.format(join_paths(get_option('prefix'), get_option('datadir'), 'taoci-calculator')),")
sub('src/meson.build', "executable('taoci-calculator', gnome_calculator_sources,", "install_data(['taoci-light.css', 'taoci-dark.css'], install_dir: join_paths(get_option('datadir'), 'taoci-calculator'))\nexecutable('taoci-calculator', gnome_calculator_sources,")
t = open('meson.build').read()
for d in ("subdir('search-provider')", "subdir('help')", "subdir('doc')", "subdir('tests')"):
    t = t.replace(d, '# Taoci: ' + d)
open('meson.build', 'w').write(t)
t = open('data/org.taoci.Calculator.desktop.in').read()
t = t.replace('Name=Calculator', 'Name=Taoci Calculator').replace('Categories=GNOME;GTK;', 'Categories=GTK;')
if 'StartupWMClass' not in t: t = t.replace('Terminal=false', 'Terminal=false\nStartupWMClass=@app_id@', 1)
open('data/org.taoci.Calculator.desktop.in', 'w').write(t)
open('data/org.taoci.Calculator.metainfo.xml.in', 'w').write('''<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>@app_id@</id>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>GPL-3.0-or-later</project_license>
  <name>Taoci Calculator</name>
  <summary>Perform arithmetic, scientific or financial calculations</summary>
  <developer id="org.taoci"><name>Taoci GNU/Linux</name></developer>
  <description><p>Taoci Calculator is the calculator of Taoci GNU/Linux, a fork of GNOME Calculator.</p></description>
  <launchable type="desktop-id">@app_id@.desktop</launchable>
  <content_rating type="oars-1.1"/>
</component>
''')
