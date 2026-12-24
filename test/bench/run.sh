#!/bin/sh
# Compares two versions of the plugin:
#   sh test/bench/run.sh [options] [old version [new version]]
# A version is anything git knows; "." is the working tree.  Without any: the
# latest tag (or HEAD~1) and the working tree.  See bench.py --help for the
# options; --quick takes less than a minute.  Needs git, python3 and Vim.
here=$(cd "$(dirname "$0")" && pwd)
exec python3 "$here/bench.py" "$@"
