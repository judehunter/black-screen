#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p bin
# shellcheck disable=SC2046
${CC:-cc} -std=c11 -O2 -Wall -Wextra -Werror -o bin/black-screen \
    linux/black-screen.c $(pkg-config --cflags --libs gtk+-3.0 x11)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
install -m 755 bin/black-screen "$stage/"
install -m 644 README.md "$stage/"
tar --owner=0 --group=0 -czf "bin/black-screen-linux-$(uname -m).tar.gz" \
    -C "$stage" black-screen README.md
