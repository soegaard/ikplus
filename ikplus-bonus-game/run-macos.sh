#!/bin/sh
# Launch IK+ using the shared development environment.
set -eu
game_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
exec "$game_dir/tools/run-racket.sh" "$game_dir/main.rkt" "$@"
