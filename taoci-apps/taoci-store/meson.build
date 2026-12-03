project('taoci-store', version: '0.1.0', license: 'GPL-3.0-or-later', meson_version: '>= 0.60')
pkgdatadir = join_paths(get_option('prefix'), get_option('datadir'), 'taoci-store')
themedir = pkgdatadir
conf = configuration_data()
conf.set('pkgdatadir', pkgdatadir)
conf.set('themedir', themedir)
configure_file(input: 'src/taoci-store.in', output: 'taoci-store', configuration: conf, install: true,
               install_dir: get_option('bindir'), install_mode: 'rwxr-xr-x')
configure_file(input: 'src/taoci_store/app.py', output: 'app.py', configuration: conf)
install_data('src/taoci_store/__init__.py', 'src/taoci_store/backends.py', install_dir: join_paths(pkgdatadir, 'taoci_store'))
install_data(meson.current_build_dir() / 'app.py', install_dir: join_paths(pkgdatadir, 'taoci_store'))
install_data('data/taoci-light.css', 'data/taoci-dark.css', install_dir: pkgdatadir)
install_data('data/org.taoci.Store.desktop', install_dir: join_paths(get_option('datadir'), 'applications'))
install_data('data/org.taoci.Store.svg', install_dir: join_paths(get_option('datadir'), 'icons', 'hicolor', 'scalable', 'apps'))
