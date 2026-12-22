#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET DBUS_SESSION_BUS_ADDRESS
bin/black-screen --help | grep 'shortcut'
exec dbus-run-session -- xvfb-run -a -s '-screen 0 800x600x24 -nolisten tcp -noreset' \
    bash -euo pipefail <<'TEST'
ulimit -c 0
export GDK_BACKEND=x11 NO_AT_BRIDGE=1 GSETTINGS_BACKEND=memory
dir=$(mktemp -d)
trap 'kill "${app:-}" 2>/dev/null || true; rm -rf "$dir"' EXIT
export XDG_CONFIG_HOME=$dir/config
libs=$(pkg-config --libs x11 xfixes)
${CC:-cc} -Wall -Wextra -Werror linux/test-frame.c -o "$dir/test-frame" $libs
start() {
    : >"$dir/ready"
    bin/black-screen >"$dir/ready" &
    app=$!
    for _ in {1..100}; do
        if grep -Fq "$1 ready" "$dir/ready"; then return; fi
        sleep .05
    done
    cat "$dir/ready"
    exit 1
}
stop() {
    bin/black-screen quit
    wait "$app"
    unset app
}
frame() {
    sleep .2
    "$dir/test-frame" "$1"
}
start Ctrl+Alt+B
bin/black-screen | grep 'already running'
if timeout 3 dbus-run-session -- bin/black-screen 2>"$dir/conflict"; then exit 1; fi
grep 'Cannot register' "$dir/conflict"
frame setup
xdotool key Num_Lock
xdotool keydown ctrl+alt+b
sleep 1
frame black
xdotool keyup b alt ctrl
frame black
xdotool key ctrl+alt+b
frame restored
xdotool key Num_Lock
bin/black-screen shortcut ctrl+shift+f8
bin/black-screen shortcut shift+ctrl+j
bin/black-screen shortcut | grep -F Ctrl+Shift+J
for bad in B Ctrl+B Ctrl+Ctrl+B Ctrl+Alt+Escape Ctrl+Shift+F99 Ctrl+Alt+F2; do
    if bin/black-screen shortcut "$bad" 2>"$dir/error"; then exit 1; fi
    grep -q 'Use two' "$dir/error"
done
xdotool key ctrl+alt+b
frame restored
xdotool key ctrl+shift+j
frame black
xdotool mousemove_relative 1 0
frame restored
stop
start Ctrl+Shift+J
# A second client on a different D-Bus session occupies the default binding.
export primary_bus=$DBUS_SESSION_BUS_ADDRESS
XDG_CONFIG_HOME="$dir/rival" dbus-run-session -- bash -euo pipefail <<'RIVAL'
bin/black-screen >"$XDG_CONFIG_HOME.log" &
owner=$!
trap 'kill "$owner" 2>/dev/null || true' EXIT
for _ in {1..100}; do
    if grep -q 'ready' "$XDG_CONFIG_HOME.log"; then break; fi
    sleep .05
done
grep -q 'ready' "$XDG_CONFIG_HOME.log"
if DBUS_SESSION_BUS_ADDRESS="$primary_bus" bin/black-screen shortcut reset 2>"$XDG_CONFIG_HOME.error"; then exit 1; fi
grep -F 'Cannot register Ctrl+Alt+B' "$XDG_CONFIG_HOME.error"
bin/black-screen quit
wait "$owner"
trap - EXIT
RIVAL
bin/black-screen shortcut | grep -F Ctrl+Shift+J
grep -Fx Ctrl+Shift+J "$dir/config/black-screen/shortcut"
# A failed settings write must release the candidate and keep the live grab.
mv "$dir/config" "$dir/saved"
touch "$dir/config"
if bin/black-screen shortcut reset 2>"$dir/error"; then exit 1; fi
grep -F 'Shortcut not changed' "$dir/error"
rm "$dir/config"
mv "$dir/saved" "$dir/config"
xdotool key ctrl+shift+j
frame black
bin/black-screen restore
frame restored
bin/black-screen shortcut reset
xdotool key ctrl+alt+b
frame black
kill -TERM "$app"
wait "$app"
unset app
frame restored
echo 'bad key' >"$dir/config/black-screen/shortcut"
start Ctrl+Alt+B
xdotool key ctrl+alt+b
frame black
stop
frame restored
bin/black-screen shortcut Ctrl+Shift+J
bin/black-screen shortcut | grep -F Ctrl+Shift+J
bin/black-screen toggle &
app=$!
frame black
bin/black-screen | grep -F 'Ctrl+Shift+J ready'
xdotool key ctrl+shift+j
frame restored
stop
echo 'PASS: shortcuts, persistence, failed write, reset, invalid config, signals and quit'
TEST
