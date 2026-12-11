#!/bin/sh
# Run from macOS or Linux using the configured Racket, sibling build, or PATH.
set -eu
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
racket_bin=${IKPLUS_RACKET:-racket}
if [ -z "${IKPLUS_RACKET:-}" ] && [ -x "$repo_dir/../racket/racket/bin/racket" ]; then
    racket_bin="$repo_dir/../racket/racket/bin/racket"
fi
if ! command -v "$racket_bin" >/dev/null 2>&1; then
    echo "Install Racket or set IKPLUS_RACKET to its executable." >&2
    exit 1
fi
exec "$racket_bin" -y "$repo_dir/run.rkt" "$@"
