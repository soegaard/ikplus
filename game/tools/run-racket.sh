#!/bin/sh
# Run a development command with the same Racket and local collections as IK+.
set -eu
tools_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
game_dir=$(CDPATH='' cd -- "$tools_dir/.." && pwd)
projects_dir=$(CDPATH='' cd -- "$game_dir/../.." && pwd)
racket_bin=${IKPLUS_RACKET:-$projects_dir/racket/racket/bin/racket}
skia_dir=${IKPLUS_SKIA:-$projects_dir/skia-for-racket}
audio_dir=${IKPLUS_AUDIO:-$projects_dir/racket-audio}
# A split Skia checkout keeps the skia collection in skia-lib, not at its root.
# IKPLUS_SKIA can name either that checkout or the collection directory itself.
if [ -f "$skia_dir/skia-lib/main.rkt" ]; then
    skia_dir="$skia_dir/skia-lib"
fi
if [ ! -x "$racket_bin" ] || [ ! -d "$skia_dir" ] || [ ! -d "$audio_dir" ]; then
    echo "Set IKPLUS_RACKET, IKPLUS_SKIA and IKPLUS_AUDIO to the local development checkouts." >&2
    exit 1
fi
if [ ! -f "$skia_dir/main.rkt" ]; then
    echo "IKPLUS_SKIA must name a Skia checkout or its skia-lib collection directory: $skia_dir" >&2
    exit 1
fi
collections=$(mktemp -d "${TMPDIR:-/tmp}/ikplus-collects.XXXXXX")
cleanup() {
    if [ -L "$collections/skia" ]; then unlink "$collections/skia"; fi
    if [ -L "$collections/racket-audio" ]; then unlink "$collections/racket-audio"; fi
    rmdir "$collections"
}
trap cleanup EXIT
ln -s "$skia_dir" "$collections/skia"
ln -s "$audio_dir" "$collections/racket-audio"
export PLTCOLLECTS="$collections:${PLTCOLLECTS-}"
cd "$game_dir"
if [ "${1-}" = "--raco" ]; then
    shift
    set -- -l raco -- "$@"
fi
# Rebuild stale development bytecode, including code from another Racket version.
"$racket_bin" -y "$@"
