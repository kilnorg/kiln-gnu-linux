#!/usr/bin/env bash
# vm-sync.sh TEMPLATE_DIRNAME...: push theme/ and icon-theme/ to the VM stage dir and install icon theme.
set -e
cd "$(dirname "$0")/.."
tar c theme icon-theme icons tools | /Users/xavi/fedeos/vm 'mkdir -p ~/taoci-apps-build/stage && tar x -C ~/taoci-apps-build/stage'
/Users/xavi/fedeos/vm 'sudo rm -rf /usr/local/share/icons/Taoci && sudo cp -r ~/taoci-apps-build/stage/icon-theme/Taoci /usr/local/share/icons/ && sudo gtk-update-icon-cache -qf /usr/local/share/icons/Taoci'
