# Black Screen

A portable Windows 10/11 tray app that covers each display with a plain black window and hides the pointer.

1. Download [BlackScreen.exe](https://github.com/judehunter/black-screen/releases/latest/download/BlackScreen.exe) and double-click it. Look for a monitor icon in the notification area (possibly under **Show hidden icons**).
2. Press **Ctrl+Alt+B** to turn the screen black. Holding the shortcut or releasing its keys won't toggle it again.
3. **Move the mouse** or **press Ctrl+Alt+B again** to restore the desktop.

To quit, right-click the monitor icon and choose **Exit**. Nothing is installed or added to startup. Launching a second copy shows a reminder. If the shortcut is already taken, free it in the other app and launch Black Screen again.

## What stays on

The monitors stay powered, and programs keep running. This overlay doesn't lock Windows or change power settings. Use **Win+L** for privacy. System prompts, notifications, or exclusive full-screen apps can appear above the overlay. A display configuration change restores the desktop; press the shortcut again to cover the new layout.

## Build

Run `build.cmd` from the repository. It uses the C# compiler included with .NET Framework 4.8 on Windows and writes `bin\BlackScreen.exe`. You can copy that single unsigned executable anywhere. No administrator access, packages, or separate SDK are required.
