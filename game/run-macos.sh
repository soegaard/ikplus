#!/bin/sh
# Launch IK+ from the game directory using the repository launcher.
set -eu
game_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
cd "$game_dir"
exec "$game_dir/../run.sh" "$@"
