config_test = executable(
  'test-config',
  'test-config.c',
  '../taoci-colours.c',
  wl_proto_headers,
  link_with: [common, tokenize],
  dependencies: [pixman, xkb, fontconfig, wayland_client, fcft, tllist])

test('config', config_test)
