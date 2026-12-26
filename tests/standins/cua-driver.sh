#!/bin/sh
# Builds the stand-in for `cua-driver` from cua-driver/main.mbt, and is it.
here=$(cd "$(dirname "$0")/../.." && pwd)
built=$(
  cd "$here" || exit
  command -v moon >/dev/null || . scripts/moon-path
  moon build --target native tests/standins/cua-driver 2>/dev/null | sed -n 's/^.* //; /cua-driver\.exe$/p' | tail -n 1
)
[ -n "$built" ] || {
  echo "the stand-in was not built" >&2
  exit 70
}
case $built in /*) ;; *) built=$here/$built ;; esac
exec "$built" "$@"
