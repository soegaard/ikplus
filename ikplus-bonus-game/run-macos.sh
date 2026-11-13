#!/bin/sh
# Development launch with both local collections and the matching Racket.
set -eu

game_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
projects_dir=$(CDPATH='' cd -- "$game_dir/../.." && pwd)
racket_bin=$projects_dir/racket/racket/bin/racket

collections=$(mktemp -d "/private/tmp/ikplus-collects.XXXXXX")
cleanup() {
    if [ -L "$collections/skia" ]; then unlink "$collections/skia"; fi
    if [ -L "$collections/racket-audio" ]; then unlink "$collections/racket-audio"; fi
    rmdir "$collections"
}
trap cleanup EXIT

ln -s "$projects_dir/skia-for-racket" "$collections/skia"
ln -s "$projects_dir/racket-audio" "$collections/racket-audio"
export PLTCOLLECTS="$collections:${PLTCOLLECTS-}"
cd "$game_dir"
"$racket_bin" main.rkt "$@"
