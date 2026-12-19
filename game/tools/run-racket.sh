#!/bin/sh
# Run a development command with the same Racket and local collections as IK+.
set -eu
tools_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
game_dir=$(CDPATH='' cd -- "$tools_dir/.." && pwd)
projects_dir=$(CDPATH='' cd -- "$game_dir/../.." && pwd)
racket_bin=${IKPLUS_RACKET:-$projects_dir/racket/racket/bin/racket}
skia_dir=${IKPLUS_SKIA:-$projects_dir/skia-for-racket}
if [ ! -x "$racket_bin" ] || [ ! -d "$skia_dir" ]; then
    echo "Set IKPLUS_RACKET and IKPLUS_SKIA to the local development checkouts." >&2
    exit 1
fi
skia_dir=$(CDPATH='' cd -- "$skia_dir" && pwd)
skia_checkout=$skia_dir
case "${skia_dir##*/}" in
    skia-core-lib|skia-lib) skia_checkout=${skia_dir%/*} ;;
esac
# From 0.80, Racket splices modules from these two locations into the skia collection.
skia_adapters=
if [ -f "$skia_checkout/skia-core-lib/main.rkt" ] &&
   [ -f "$skia_checkout/skia-lib/gpu-gui.rkt" ]; then
    skia_dir="$skia_checkout/skia-core-lib"
    skia_adapters="$skia_checkout/skia-lib"
elif [ -f "$skia_checkout/skia-lib/main.rkt" ]; then
    skia_dir="$skia_checkout/skia-lib"
fi
if [ ! -f "$skia_dir/main.rkt" ] || [ ! -f "$skia_dir/gpu.rkt" ] ||
   [ ! -f "${skia_adapters:-$skia_dir}/bitmap.rkt" ] ||
   [ ! -f "${skia_adapters:-$skia_dir}/gpu-gui.rkt" ]; then
    echo "IKPLUS_SKIA must name a Skia checkout or one of its package directories: $skia_checkout" >&2
    exit 1
fi
collections=$(mktemp -d "${TMPDIR:-/tmp}/ikplus-collects.XXXXXX")
cleanup() {
    if [ -L "$collections/adapters/skia" ]; then unlink "$collections/adapters/skia"; fi
    if [ -d "$collections/adapters" ]; then rmdir "$collections/adapters"; fi
    if [ -L "$collections/skia" ]; then unlink "$collections/skia"; fi
    rmdir "$collections"
}
trap cleanup EXIT
ln -s "$skia_dir" "$collections/skia"
collection_paths=$collections
if [ -n "$skia_adapters" ]; then
    mkdir "$collections/adapters"
    ln -s "$skia_adapters" "$collections/adapters/skia"
    collection_paths="$collection_paths:$collections/adapters"
fi
export PLTCOLLECTS="$collection_paths:${PLTCOLLECTS-}"
cd "$game_dir"
if [ "${1-}" = "--raco" ]; then
    shift
    set -- -l raco -- "$@"
fi
# Rebuild stale development bytecode, including code from another Racket version.
"$racket_bin" -y "$@"
