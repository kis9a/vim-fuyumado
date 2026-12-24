#!/bin/sh
# Runs the tests, each file in a Vim of its own:
#   sh test/run.sh [vim] [name ...]
# Prints one line per file (with V=1, per check), and exits non-zero when a
# check fails.  Nothing outside of a temporary directory is written.
here=$(dirname "$0")
unset TMUX STY TERM_PROGRAM
vim=${1:-vim}
[ $# -gt 0 ] && shift
if [ $# -eq 0 ]; then
  for f in "$here"/*_test.vim; do
    n=${f##*/}
    set -- "$@" "${n%_test.vim}"
  done
  # what needs a terminal
  command -v python3 >/dev/null && set -- "$@" cursor
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/fuyumado-test.XXXXXX") || exit 1
failed=0
for name in "$@"; do
  mkdir "$tmp/$name"
  if [ -f "$here/${name}_test.py" ]; then
    out="$tmp/$name/out"
    if python3 "$here/${name}_test.py" "$vim" "$tmp/$name" >"$out" 2>&1; then
      grep '^note' "$out"
      echo "passed $name, $(grep -c '^ok' "$out") checks"
    else
      failed=$((failed + 1))
      grep -v '^ok' "$out"
      echo "FAILED $name"
    fi
    continue
  fi
  FUYUMADO_TMP="$tmp/$name" TERM=xterm-256color LC_ALL=${LC_ALL:-en_US.UTF-8} \
    "$vim" -Nu NONE -i NONE -n --not-a-term --cmd 'set encoding=utf-8 columns=100 lines=30' \
    -S "$here/${name}_test.vim" </dev/null >/dev/null 2>&1
  code=$?
  out="$tmp/$name/out"
  if [ -f "$out" ]; then
    if [ -n "$V" ]; then cat "$out"; else grep -E '^(FAIL|note)' "$out"; fi
  fi
  if [ $code -ne 0 ] || ! grep -q '^end' "$out" 2>/dev/null; then
    failed=$((failed + 1))
    echo "FAILED $name (exit $code)"
  else
    echo "passed $name, $(grep -c '^ok' "$out") checks"
  fi
done
find "$tmp" -type f -delete
find "$tmp" -depth -type d -exec rmdir {} \;
[ $failed -eq 0 ] || { echo "$failed of $# files failed"; exit 1; }
echo "all $# files passed"
