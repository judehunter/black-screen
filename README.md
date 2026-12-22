# Black Screen

Press **Ctrl+Alt+B** (**Control+Option+B** on Mac) to cover your displays in black and hide the pointer. Press it again or move the mouse to restore the desktop.

The monitors stay powered, and programs keep running. This isn't a screen lock. Other apps may still receive keystrokes, and system prompts, notifications, or exclusive full-screen apps can appear above the covers. Use your OS lock screen for privacy.

## Run

Download your platform's file from [Releases](https://github.com/judehunter/black-screen/releases). No startup entries or display power settings are changed.

**Windows 10/11** · Double-click `BlackScreen.exe`. Right-click the monitor icon in the notification area (possibly under **Show hidden icons**) and choose **Exit** to quit. The executable is unsigned and uses .NET Framework 4.8.

**macOS 11 or later** · Unzip `black-screen-macos-universal.zip` and open **Black Screen.app** on an Intel or Apple Silicon Mac. Click its monitor icon in the menu bar to quit. Test builds are ad-hoc signed, without Apple notarization. Gatekeeper may block downloaded copies; if you prefer, build locally with the instructions below. The shortcut uses the physical B position on a US keyboard.

If shortcut registration fails on Windows, macOS or X11, close the app using that shortcut or change its binding, then reopen Black Screen.

**Linux** · Extract `black-screen-linux-x86_64.tar.gz` to a permanent folder. The binary needs glibc 2.34+, GTK 3.24 with X11 and Wayland support, libX11, and a desktop D-Bus session. Run commands below from the extracted directory.

- **X11:** Run `./black-screen` and leave it running. The app registers the shortcut itself. Press Ctrl+C in that terminal to quit.
- **Wayland:** Assign **Ctrl+Alt+B** to the command `/absolute/path/to/black-screen toggle` using your desktop settings. Get the executable's full path with `realpath ./black-screen` and append ` toggle`. The first shortcut press starts the app and covers the displays; later invocations reach the same process. Running without arguments prints setup instructions.
- **Recovery:** `./black-screen restore` removes the covers. `./black-screen quit` also exits. You can use the command binding on X11 instead of running the built-in shortcut listener.

### Wayland shortcut setup

Use the desktop's global binding so the shortcut still works while the covers are full-screen. Enable a single invocation per press, with key repeat off. If the shortcut is taken, remove the conflicting assignment first.

- **GNOME:** Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts → Add. Set **Command** to the full command above and record Ctrl+Alt+B.
- **KDE Plasma:** System Settings → Keyboard → Shortcuts → Add New → Command or Script. Enter the full command and assign Ctrl+Alt+B.
- **Sway:** Add `bindsym --no-repeat Ctrl+Mod1+b exec /absolute/path/to/black-screen toggle` to the Sway config and reload it.

Wayland gives the compositor control over shortcut delivery, repeat behavior, fullscreen placement and layering. Black Screen requests one fullscreen surface per output. Some compositors, games that inhibit shortcuts, and apps using pointer capture can interfere. If your desktop sends repeated commands while held, select a non-repeating or key-release binding. Display layout changes dismiss the covers.

## Build from source

From the repository root, run the command for your OS. Outputs go in `bin/`.

- **Windows:** `build.cmd` uses the .NET Framework C# compiler included with Windows.
- **macOS:** `sh macos/build.sh` uses Xcode Command Line Tools with a macOS 11+ SDK. It builds both architectures, verifies the universal binary, signs locally and creates the ZIP.
- **Linux:** `sh linux/build.sh` uses a C11 compiler, `pkg-config`, GTK 3 and X11 development headers (`gcc pkg-config libgtk-3-dev libx11-dev` on Ubuntu). It creates the executable and a tarball for the build machine's architecture.

## Verification

`bash linux/test-x11.sh` uses Xvfb, xauth, xdotool, libXfixes development headers and `dbus-run-session`. `bash linux/test-wayland.sh` uses headless Sway, swaybg, grim, wlrctl and `dbus-run-session`. Both create isolated displays. The macOS workflow builds the bundle and tests the event handler, panels and pointer comparison on disposable runners. It uses synthetic hotkey events and an offset pointer baseline.

On real hardware, check each display (including mixed scaling), hold and release the shortcut, press it again, and repeat with a small mouse move. Verify that quitting releases the binding and restores the cursor.
