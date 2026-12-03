project('taoci-tools', version: '0.1.0', license: 'GPL-3.0-or-later', meson_version: '>= 0.60')
# Taoci Tools: Update Manager, Driver Manager, Welcome, Snapshots & Repair (Python, GTK4/libadwaita).
# Reuses Taoci Store's theme and apt helpers (taoci-store must be installed with the same prefix).
prefix = get_option('prefix')
pkgdatadir = prefix / get_option('datadir') / 'taoci-tools'
libexecdir = prefix / get_option('libexecdir')
conf = configuration_data()
conf.set('pkgdatadir', pkgdatadir)
conf.set('storedir', prefix / get_option('datadir') / 'taoci-store')
conf.set('helper', libexecdir / 'taoci-tools-helper')
conf.set('bindir', prefix / get_option('bindir'))
foreach tool : ['update', 'drivers', 'welcome', 'repair']
  configure_file(input: 'src/taoci-tool.in', output: 'taoci-' + tool,
                 configuration: {'pkgdatadir': pkgdatadir, 'tool': tool},
                 install: true, install_dir: get_option('bindir'), install_mode: 'rwxr-xr-x')
  install_data('data/org.taoci.' + tool + '.desktop', install_dir: get_option('datadir') / 'applications')
endforeach
configure_file(input: 'src/taoci_tools/common.py', output: 'common.py', configuration: conf)
install_data(meson.current_build_dir() / 'common.py', install_dir: pkgdatadir / 'taoci_tools')
install_data('src/taoci_tools/__init__.py', 'src/taoci_tools/update.py', 'src/taoci_tools/drivers.py',
             'src/taoci_tools/welcome.py', 'src/taoci_tools/repair.py', install_dir: pkgdatadir / 'taoci_tools')
install_data('src/taoci-tools-helper', install_dir: get_option('libexecdir'), install_mode: 'rwxr-xr-x')
configure_file(input: 'src/taoci-welcome-firstrun.in', output: 'taoci-welcome-firstrun', configuration: conf,
               install: true, install_dir: get_option('libexecdir'), install_mode: 'rwxr-xr-x')
configure_file(input: 'data/taoci-welcome-firstrun.service.in', output: 'taoci-welcome-firstrun.service',
               configuration: {'libexecdir': libexecdir}, install: true, install_dir: prefix / 'lib/systemd/user')
# polkit reads only /usr/share/polkit-1/actions: the image hook links this file there
configure_file(input: 'data/org.taoci.tools.policy.in', output: 'org.taoci.tools.policy', configuration: conf,
               install: true, install_dir: get_option('datadir') / 'polkit-1/actions')
