# taoci-calculator executable
gnome_calculator_vala_sources = [
  'taoci-calculator.vala',
  'taoci-theme-adw.c',
  'math-buttons.vala',
  'math-converter.vala',
  'math-display.vala',
  'math-preferences.vala',
  'math-popover.vala',
  'math-function-popover.vala',
  'math-variable-popover.vala',
  'math-window.vala',
  'math-history.vala',
]

gnome_calculator_resource_files = files('ui/taoci-calculator.gresource.xml')
gnome_calculator_resources = gnome.compile_resources('org.taoci.Calculator', gnome_calculator_resource_files, source_dir : ['ui'])

gnome_calculator_sources = [
  gnome_calculator_vala_sources,
  gnome_calculator_resources,
]

gnome_calculator_deps = [
  glib,
  gobject,
  gtk,
  gtksourceview,
  libadwaita,
  mpc,
  mpfr,
  posix
]

gnome_calculator_vala_flags = [
  '--target-glib', glib_min_version,
  '--vapidir=' + meson.current_source_dir(),
  '--pkg', 'config',
  '--gresources', gnome_calculator_resource_files,
  '--vapidir='+gcalc_vapi_dir
]

gnome_calculator_c_flags = [
  '-DTAOCI_THEME_DIR="@0@"'.format(join_paths(get_option('prefix'), get_option('datadir'), 'taoci-calculator')),
  '-include', 'config.h',
]

gnome_calculator_includes = [
  config_h_dir,
  include_directories('../lib'),
]

install_data(['taoci-light.css', 'taoci-dark.css'], install_dir: join_paths(get_option('datadir'), 'taoci-calculator'))
executable('taoci-calculator', gnome_calculator_sources,
  dependencies: gnome_calculator_deps,
  include_directories: gnome_calculator_includes,
  vala_args: gnome_calculator_vala_flags,
  c_args: gnome_calculator_c_flags,
  link_with: [libcalculator, lib_mpfrg],
  install: true,
)


# gcalccmd executable
gcalccmd_sources = [
  'gcalccmd.vala',
]

gcalccmd_deps = [
  gio,
  glib,
  gobject,
  gtk,
  gtksourceview,
  mpc,
  mpfr,
  posix,
  libmpfr_inc_libh_dep
]

gcalccmd_vala_flags = [
  '--vapidir=' + meson.current_source_dir(),
  '--pkg', 'config',
  '--vapidir='+gcalc_vapi_dir
]

gcalccmd_includes = [
  config_h_dir,
  include_directories('../lib'),
]

executable('gcalccmd', gcalccmd_sources,
  dependencies: gcalccmd_deps,
  link_with: [libcalculator, lib_mpfrg],
  include_directories: gcalccmd_includes,
  vala_args: gcalccmd_vala_flags,
  install: true,
)
