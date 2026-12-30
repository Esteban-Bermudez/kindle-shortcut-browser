#!/bin/bash
# Name: Example Shortcut
# Author: Esteban-Bermudez
# DontUseFBInk

ENGINE="${SHORTCUT_BROWSER_DIR:-/mnt/us/shortcutbrowser}/engine.sh"
[ -f "$ENGINE" ] || ENGINE="$(cd "$(dirname "$0")" && pwd)/shortcutbrowser/engine.sh"
exec /bin/bash "$ENGINE" -n "Example"
