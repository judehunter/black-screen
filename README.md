# Black Screen

Press **Ctrl+Alt+B** to cover your displays in black and hide the pointer. Press the same shortcut again or move the mouse to restore the desktop. You can change the shortcut. On Wayland, assign it in desktop settings first.

The monitors stay powered, and programs keep running. This isn't a screen lock. Other apps may still receive keystrokes, and system prompts, notifications, or exclusive full-screen apps can appear above the covers. Use your OS lock screen for privacy.

## Download Black Screen 1.1.0

- [Windows 10/11 — BlackScreen.exe](https://github.com/judehunter/black-screen/releases/download/v1.1.0/BlackScreen.exe)
- [Linux x86-64 — black-screen-linux-x86_64.tar.gz](https://github.com/judehunter/black-screen/releases/download/v1.1.0/black-screen-linux-x86_64.tar.gz)
- [macOS — source only, unbuilt and unverified](#macos--experimental-source-only)

See the [release notes](https://github.com/judehunter/black-screen/releases/tag/v1.1.0) for SHA-256 checksums. No startup entries or display power settings are changed.

### Windows 10/11

Double-click `BlackScreen.exe`. Right-click the monitor icon in the notification area (possibly under **Show hidden icons**) to see the current shortcut or choose **Exit**. The executable is unsigned and uses .NET Framework 4.8.

Choose **Shortcut**, select a combination, then **Save**. **Reset** selects the default; click **Save** to confirm. **Cancel** leaves the current binding alone. Use two or three of Ctrl, Alt and Shift with a letter, digit or F1–F11. If the combination is taken or can't be saved, the previous binding stays active. Settings are in `%LOCALAPPDATA%\BlackScreen\shortcut.txt`.

### Linux x86-64

Extract `black-screen-linux-x86_64.tar.gz` to a permanent folder. The binary needs glibc 2.34+, GLib 2.66+, GTK 3.24 with X11 and Wayland support, libX11 and a desktop D-Bus session. Run these commands from the extracted directory.

**X11:** Run `./black-screen` and leave it running. In another terminal, inspect, change or reset the binding:

```sh
./black-screen shortcut                 # Show the shortcut
./black-screen shortcut Ctrl+Shift+J    # Change and save it
./black-screen shortcut reset           # Return to Ctrl+Alt+B
```

Use two or three of Ctrl, Alt and Shift with a letter, digit or F1–F12. Ctrl+Alt+function keys are reserved for virtual consoles. Changes apply immediately if the listener is running. Invalid or unavailable choices leave the current shortcut intact. The setting is stored in `$XDG_CONFIG_HOME/black-screen/shortcut` (usually `~/.config/black-screen/shortcut`). To recover from a startup conflict, set another shortcut and relaunch.

**Recovery on either Linux desktop:** `./black-screen restore` clears the covers and `./black-screen quit` exits. On X11, Ctrl+C in the listener's terminal also exits.

### Wayland shortcut setup

In desktop settings, assign **Ctrl+Alt+B** or another free global shortcut to `/absolute/path/to/black-screen toggle`. Run `realpath ./black-screen` to get the full path and append ` toggle`. The first press starts the app and covers the displays. Later presses reach the same process. Change or remove the shortcut in the same settings. Use a single invocation per press, with key repeat off.

- **GNOME:** Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts → Add. Set **Command** to the full command above and record Ctrl+Alt+B.
- **KDE Plasma:** System Settings → Keyboard → Shortcuts → Add New → Command or Script. Enter the full command and assign Ctrl+Alt+B.
- **Sway:** Add `bindsym --no-repeat Ctrl+Mod1+b exec /absolute/path/to/black-screen toggle` to the Sway config and reload it.

Wayland gives the compositor control over shortcut delivery, repeat behavior, fullscreen placement and layering. Black Screen requests one fullscreen surface per output. Some compositors, games that inhibit shortcuts, and apps using pointer capture can interfere. If your desktop sends repeated commands while held, select a non-repeating or key-release binding. Display layout changes dismiss the covers.

## Build from source

From the repository root, run the command for your OS. Outputs go in `bin/`.

- **Windows:** `build.cmd` uses the .NET Framework C# compiler included with Windows. Quit any running copy before replacing the executable.
- **Linux:** `sh linux/build.sh` uses a C11 compiler, `pkg-config`, GTK 3 and X11 development headers (`gcc pkg-config libgtk-3-dev libx11-dev` on Ubuntu). It creates the executable and a tarball for the build machine's architecture.

### macOS — experimental source only

The `macos/` code targets macOS 11+ on Intel and Apple Silicon. It has had a static review only. **There is no Mac binary to download.** Download the [1.1.0 source archive](https://github.com/judehunter/black-screen/archive/refs/tags/v1.1.0.zip), extract it, and open Terminal in the extracted repository. With Xcode Command Line Tools and a macOS 11+ SDK that supports both architectures:

```sh
sh macos/build.sh
open "bin/Black Screen.app"
```

The build script requests both architectures, checks them with `lipo`, and signs the app locally (ad hoc, without notarization). The default shortcut is **Control+Option+B** (physical US key positions). Click the menu-bar monitor icon to quit or select **Shortcut**. Choose a combination and **Save**, **Reset** then **Save**, or **Cancel**. The setting lives in `~/Library/Application Support/Black Screen/shortcut.txt`.

**Optional Mac smoke test:** Quit the app first. Use a spare logged-in graphical session with no active work; this test registers the shortcut and briefly blacks out every display. The first command only compiles the test. The second explicitly enables it. A ten-second process timeout limits the blackout.

```sh
xcrun clang -Wall -Wextra -fobjc-arc macos/test.m macos/Shortcut.m -framework Cocoa -framework Carbon -o bin/test-mac
bin/test-mac --allow-blackout
```

The test sends events to its own handler, samples the rendered panels and changes the stored pointer baseline to exercise restoration. It leaves the physical mouse alone. Real key delivery, mouse movement, cursor visibility and full-screen Spaces still need manual testing.

## Verification

`build.cmd test` checks Windows blackout and shortcut behavior using unshown forms, temporary settings and simulated registrations. It does not register a real hotkey or hide the pointer.

After building on Linux, `bash linux/test-x11.sh` uses Xvfb, xauth, xdotool, libXfixes development headers and `dbus-run-session`. `bash linux/test-wayland.sh` uses headless Sway, swaybg, grim, wlrctl and `dbus-run-session`. Both create isolated displays. GNOME and KDE setup instructions have not been tested on those desktops.

On real hardware, check each display (including mixed scaling), hold and release the shortcut, press it again, and repeat with a small mouse move. Verify that quitting releases the binding and restores the cursor.

## License

[MIT](LICENSE)

## AI disclosure

> This is a tiny vibe-coded app that I didn't care to spend my own time on. Use at your own risk.
