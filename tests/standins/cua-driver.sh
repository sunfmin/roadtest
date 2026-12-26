#!/bin/sh
# Builds the stand-in for `cua-driver` from cua-driver/main.mbt, and is it.
case ${CUA_STANDIN:-.} in
  /*) ;;
  *) export CUA_STANDIN="$PWD/${CUA_STANDIN:-.}" ;;
esac
cd "$(dirname "$0")/../.." || exit
# Outside the gate the installed moon may be off PATH. Avoid a channel
# lookup for every call, including three in the same session.
PATH="$PATH:${MOON_HOME:-$HOME/.moon}/bin"
command -v moon >/dev/null || . scripts/moon-path || exit 70
exec moon run --quiet --target native tests/standins/cua-driver -- "$@"
