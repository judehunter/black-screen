using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Black Screen")]
[assembly: AssemblyVersion("1.0.0.0")]

internal sealed class BlackScreen : NativeWindow, IDisposable
{
    private const int HotkeyId = 1;
    private const int ModAlt = 0x0001, ModControl = 0x0002, ModNoRepeat = 0x4000;
    private const int WmHotkey = 0x0312, WmDisplayChange = 0x007E, WmClose = 0x0010;

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr window, int id, int modifiers, Keys key);

    [DllImport("user32.dll")]
    private static extern bool UnregisterHotKey(IntPtr window, int id);

    private readonly List<Cover> covers = new List<Cover>();
    private Point initialPointer;
    private bool registered;

    [STAThread]
    private static int Main()
    {
        bool first;
        using (var instance = new Mutex(false, @"Local\BlackScreen.5B9A4226", out first))
        {
            if (!first)
            {
                MessageBox.Show("Black Screen is already running. Press Ctrl+Alt+B to toggle it, " +
                    "or right-click its tray icon to exit.", "Black Screen",
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return 1;
            }

            Application.EnableVisualStyles();
            using (var app = new BlackScreen())
            {
                app.CreateHandle(new CreateParams { Caption = "Black Screen" });
                app.registered = RegisterHotKey(app.Handle, HotkeyId,
                    ModControl | ModAlt | ModNoRepeat, Keys.B);
                if (!app.registered)
                {
                    var error = new Win32Exception(Marshal.GetLastWin32Error());
                    MessageBox.Show("Could not register Ctrl+Alt+B. Another app may be using it. " +
                        "Free the shortcut and launch Black Screen again.\n\n" + error.Message,
                        "Black Screen", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return 2;
                }

                using (var icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath))
                using (var menu = new ContextMenuStrip())
                using (var tray = new NotifyIcon())
                {
                    menu.Items.Add("Exit", null, delegate { Application.ExitThread(); });
                    tray.Icon = icon;
                    tray.Text = "Black Screen (Ctrl+Alt+B)";
                    tray.ContextMenuStrip = menu;
                    tray.Visible = true;
                    Application.Run();
                }
            }
        }
        return 0;
    }

    protected override void WndProc(ref Message message)
    {
        switch (message.Msg)
        {
            case WmHotkey:
                if (message.WParam.ToInt32() == HotkeyId)
                {
                    if (covers.Count == 0) Blackout();
                    else Restore();
                }
                return;
            case WmDisplayChange:
                // A monitor may have moved or disappeared. Rebuild on the next press.
                Restore();
                break;
            case WmClose:
                Application.ExitThread();
                return;
        }
        base.WndProc(ref message);
    }

    private void Blackout()
    {
        initialPointer = Cursor.Position;
        Cursor.Hide();
        foreach (var screen in Screen.AllScreens)
        {
            var cover = new Cover(screen.Bounds);
            covers.Add(cover);
            cover.MouseMove += OnMouseMove;
            cover.Show();
        }
    }

    private void OnMouseMove(object sender, MouseEventArgs e)
    {
        // Showing a window can send WM_MOUSEMOVE even when the pointer stayed still.
        if (((Cover)sender).PointToScreen(e.Location) != initialPointer) Restore();
    }

    private void Restore()
    {
        if (covers.Count == 0) return;
        Cursor.Show();
        foreach (var cover in covers) cover.Dispose();
        covers.Clear();
    }

    public void Dispose()
    {
        Restore();
        if (registered) UnregisterHotKey(Handle, HotkeyId);
        DestroyHandle();
    }

    private sealed class Cover : Form
    {
        public Cover(Rectangle bounds)
        {
            Text = "Black Screen";
            BackColor = Color.Black;
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            Bounds = bounds;
            TopMost = true;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                var parameters = base.CreateParams;
                parameters.ExStyle |= 0x0080; // WS_EX_TOOLWINDOW: omit from Alt+Tab.
                return parameters;
            }
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            // Alt+F4 must not leave the other displays covered or the cursor hidden.
            if (e.CloseReason == CloseReason.UserClosing) e.Cancel = true;
            base.OnFormClosing(e);
        }
    }
}
