#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p bin
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
flags=$(pkg-config --cflags --libs gtk+-3.0 x11)
# shellcheck disable=SC2086
${CC:-cc} -std=c11 -O2 -Wall -Wextra -Werror -o "$stage/black-screen" \
    linux/black-screen.c linux/shortcut.c $flags
chmod 755 "$stage/black-screen"
install -m 644 README.md LICENSE "$stage/"
tar --owner=0 --group=0 -czf "$stage/package.tar.gz" \
    -C "$stage" black-screen README.md LICENSE
mv -f "$stage/black-screen" bin/black-screen
mv -f "$stage/package.tar.gz" "bin/black-screen-linux-$(uname -m).tar.gz"
