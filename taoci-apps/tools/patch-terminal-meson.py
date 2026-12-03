import re, os
t = open("meson.build").read()
t = t.replace("executable(\n  'foot',", "executable(\n  'taoci-terminal',", 1)
t = t.replace("  'foot-features.c', 'foot-features.h',\n  'ime.c'", "  'foot-features.c', 'foot-features.h',\n  'taoci-colours.c', 'taoci-colours.h',\n  'ime.c'", 1)
t = t.replace("executable(\n  'footclient',", "executable(\n  'taoci-terminal-client',", 1)
t = t.replace("  'foot.desktop', 'foot-server.desktop', 'footclient.desktop',", "  'org.taoci.Terminal.desktop',", 1)
t = t.replace("install_data('foot.ini', install_dir: join_paths(get_option('sysconfdir'), 'xdg', 'foot'))",
  "install_data('taoci-terminal.ini', install_dir: join_paths(get_option('sysconfdir'), 'xdg', 'taoci-terminal'))\n"
  "install_data('org.taoci.Terminal.svg', install_dir: join_paths(get_option('datadir'), 'icons', 'hicolor', 'scalable', 'apps'))\n"
  "install_data('taoci-terminal-scheme', install_dir: get_option('bindir'), install_mode: 'rwxr-xr-x')", 1)
t = t.replace("subdir('completions')\nsubdir('icons')\nsubdir('utils')\n", "# Taoci: completions, icons and utils of upstream are not installed\n", 1)
t = t.replace("project('foot', 'c',", "project('taoci-terminal', 'c',", 1)
open("meson.build", "w").write(t)
os.rename("foot.ini", "taoci-terminal.ini")
for f in ("foot.desktop", "footclient.desktop", "foot-server.desktop", "foot-server.service.in", "foot-server.socket"):
    os.remove(f)
