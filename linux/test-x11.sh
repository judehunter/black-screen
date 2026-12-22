#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} != --session ]]; then
    unset DISPLAY WAYLAND_DISPLAY
    exec dbus-run-session -- xvfb-run -a -s '-screen 0 800x600x24 -nolisten tcp -noreset' \
        bash linux/test-x11.sh --session
fi
[[ $XAUTHORITY == */xvfb-run.*/Xauthority ]]
export GDK_BACKEND=x11 NO_AT_BRIDGE=1
${CC:-cc} -Wall -Wextra -Werror linux/test-frame.c -o bin/test-frame $(pkg-config --libs x11 xfixes)
dir=$(mktemp -d)
trap 'kill "${app:-}" 2>/dev/null || true; rm -rf "$dir"' EXIT
bin/black-screen >"$dir/ready" &
app=$!
for _ in {1..100}; do
    if grep -q 'ready' "$dir/ready"; then break; fi
    sleep .05
done
grep -q 'ready' "$dir/ready"
bin/black-screen | grep 'already running'
if timeout 3 dbus-run-session -- bin/black-screen 2>"$dir/conflict"; then exit 1; fi
grep 'Cannot register' "$dir/conflict"
bin/test-frame setup
xdotool keydown ctrl+alt+b
sleep 1
bin/test-frame black
xdotool keyup b alt ctrl
sleep .15
bin/test-frame black
xdotool key ctrl+alt+b
sleep .2
bin/test-frame restored
xdotool key ctrl+alt+b
sleep .2
bin/test-frame black
xdotool mousemove_relative 1 0
sleep .2
bin/test-frame restored
xdotool key ctrl+alt+b
sleep .2
bin/test-frame black
bin/black-screen quit
wait "$app"
unset app
bin/test-frame restored
