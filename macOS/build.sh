#!/bin/sh
# Run with Apple's command line tools and Python 3. No downloaded dependencies.
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec python3 "$source_dir/package.py" "$@"
