#!/bin/bash
# Run in an isolated two-output Sway session, never on a user's compositor.
set -euo pipefail
cd "$(dirname "$0")/.."
unset WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY SWAYSOCK DBUS_SESSION_BUS_ADDRESS
exec dbus-run-session -- bash -euo pipefail <<'TEST'
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d)
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=2
export GDK_BACKEND=wayland NO_AT_BRIDGE=1 GSETTINGS_BACKEND=memory
export PATH="$PWD/bin:$PATH"
dir=$XDG_RUNTIME_DIR
export XDG_CONFIG_HOME=$dir/config-home
trap 'kill ${app:-} ${compositor:-} 2>/dev/null || true; wait || true; rm -rf "$dir"' EXIT
cat >"$dir/config" <<EOF
xwayland disable
output HEADLESS-1 mode 800x600 pos 0 0
output HEADLESS-2 mode 800x600 pos 800 0
output * bg #cc4444 solid_color
default_border none
focus_follows_mouse no
bindsym --no-repeat Ctrl+Mod1+b exec black-screen toggle
EOF
sway -c "$dir/config" >"$dir/log" 2>&1 &
compositor=$!
for _ in {1..100}; do
    if [[ -S $dir/wayland-1 || -S $dir/wayland-0 ]]; then break; fi
    sleep .05
done
if [[ -S $dir/wayland-1 ]]; then export WAYLAND_DISPLAY=wayland-1
elif [[ -S $dir/wayland-0 ]]; then export WAYLAND_DISPLAY=wayland-0
else cat "$dir/log"; exit 1; fi
export SWAYSOCK=$dir/sway-ipc.$UID.$compositor.sock
[[ -S $SWAYSOCK ]]
sleep .3
bin/black-screen | grep 'Wayland'
bin/black-screen shortcut | grep 'Wayland'
if bin/black-screen shortcut Ctrl+Shift+F8; then exit 1; fi
[[ ! -e $XDG_CONFIG_HOME/black-screen/shortcut ]]
frame() {
    grim -t ppm "$dir/frame"
    # Strip the three PPM header lines and compare all RGB bytes with zero.
    tail -n +4 "$dir/frame" > "$dir/rgb"
    [[ $(wc -c <"$dir/rgb") == 2880000 ]]
}
black() {
    sleep .35
    frame
    cmp -n 2880000 "$dir/rgb" /dev/zero || { swaymsg -t get_tree; cat "$dir/log"; exit 1; }
    echo "Both 800x600 Wayland outputs are solid black."
}
restored() {
    sleep .25
    frame
    cmp "$dir/original" "$dir/rgb"
    echo "Both outputs restored."
}
wlrctl pointer move 20 20
frame
! cmp -s -n 2880000 "$dir/rgb" /dev/zero || exit 1
cp "$dir/rgb" "$dir/original"
bin/black-screen toggle &
app=$!
black
wlrctl keyboard type b modifiers CTRL,ALT
restored
wlrctl keyboard type b modifiers CTRL,ALT
black
# The headless seat has no permanent mouse. wlrctl attaches a pointer
# for each move, so the first enter supplies the initial coordinates.
for _ in {1..12}; do
    wlrctl pointer move 5 2
    sleep .025
done
restored
bin/black-screen toggle
black
swaymsg -q output HEADLESS-1 mode 640x480
sleep .25
swaymsg -q output HEADLESS-1 mode 800x600
restored
bin/black-screen toggle
black
bin/black-screen quit
wait "$app"
unset app
restored
TEST
