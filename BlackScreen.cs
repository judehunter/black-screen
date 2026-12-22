using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Black Screen")]
[assembly: AssemblyCopyright("Copyright (c) 2026 judehunter")]
[assembly: AssemblyVersion("1.1.0.2")]
[assembly: AssemblyInformationalVersion("1.1.0-beta.2")]

internal sealed class BlackScreen : NativeWindow, IDisposable
{
    private const int WmHotkey = 0x0312, WmDisplayChange = 0x007E, WmClose = 0x0010;

    private readonly Blackout blackout = new Blackout(form => form.Show(), hidden =>
    {
        if (hidden) Cursor.Hide();
        else Cursor.Show();
    });
    private Shortcut shortcut;
    private bool editing;

    [STAThread]
    private static int Main()
    {
        // Let using blocks uncover the desktop before reporting UI thread failures.
        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
        try { return Run(); }
        catch (Exception error)
        {
            MessageBox.Show("Black Screen stopped.\n\n" + error.Message, "Black Screen",
                MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 3;
        }
    }

    private static int Run()
    {
        bool first;
        using (var instance = new Mutex(false, @"Local\BlackScreen.5B9A4226", out first))
        {
            if (!first)
            {
                MessageBox.Show("Black Screen is already running. Right-click its tray icon " +
                    "to see or change the shortcut, or to exit.", "Black Screen",
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return 1;
            }

            Application.EnableVisualStyles();
            using (var app = new BlackScreen())
            {
                app.CreateHandle(new CreateParams { Caption = "Black Screen" });
                app.shortcut = new Shortcut(app.Handle);
                try { app.shortcut.Load(); }
                catch (Exception error)
                {
                    MessageBox.Show(error.Message + "\n\nChoose a shortcut or cancel to exit.",
                        "Black Screen", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    if (!app.EditShortcut()) return 2;
                }

                using (var icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath))
                using (var menu = new ContextMenuStrip())
                using (var tray = new NotifyIcon())
                {
                    var edit = menu.Items.Add("");
                    Action update = delegate
                    {
                        tray.Text = "Black Screen (" + app.shortcut.Current + ")";
                        edit.Text = "Shortcut: " + app.shortcut.Current + "...";
                    };
                    edit.Click += delegate { if (app.EditShortcut()) update(); };
                    update();
                    menu.Items.Add("License", null, delegate
                    {
                        using (var reader = new StreamReader(Assembly.GetExecutingAssembly()
                            .GetManifestResourceStream("BlackScreen.LICENSE")))
                            MessageBox.Show(reader.ReadToEnd(), "Black Screen license");
                    });
                    menu.Items.Add(new ToolStripSeparator());
                    menu.Items.Add("Exit", null, delegate { Application.ExitThread(); });
                    tray.Icon = icon;
                    tray.ContextMenuStrip = menu;
                    tray.Visible = true;
                    Application.Run();
                }
            }
        }
        return 0;
    }

    private bool EditShortcut()
    {
        if (editing) return false;
        editing = true;
        try
        {
            using (var dialog = new ShortcutDialog(shortcut))
                return dialog.ShowDialog() == DialogResult.OK;
        }
        finally { editing = false; }
    }

    protected override void WndProc(ref Message message)
    {
        switch (message.Msg)
        {
            case WmHotkey:
                if (!editing && shortcut != null && shortcut.Id != 0 && message.WParam == (IntPtr)shortcut.Id)
                    blackout.Toggle(Cursor.Position, Array.ConvertAll(Screen.AllScreens, s => s.Bounds));
                return;
            case WmDisplayChange:
                // A monitor may have moved or disappeared. Rebuild on the next press.
                blackout.Restore();
                break;
            case WmClose:
                Application.ExitThread();
                return;
        }
        base.WndProc(ref message);
    }

    public void Dispose()
    {
        blackout.Dispose();
        if (shortcut != null) shortcut.Dispose();
        DestroyHandle();
    }
}

// Keep the two desktop side effects replaceable so tests can use unshown forms.
internal sealed class Blackout : IDisposable
{
    private readonly Action<Form> show;
    private readonly Action<bool> setCursorHidden;
    private readonly List<Form> covers = new List<Form>();
    private Point initialPointer;
    private bool active;

    internal Blackout(Action<Form> show, Action<bool> setCursorHidden)
    {
        this.show = show;
        this.setCursorHidden = setCursorHidden;
    }

    internal void Toggle(Point pointer, Rectangle[] screens)
    {
        if (active)
        {
            Restore();
            return;
        }
        if (screens.Length == 0) return;

        initialPointer = pointer;
        setCursorHidden(true);
        active = true;
        try
        {
            foreach (var bounds in screens)
            {
                var cover = new Cover(bounds);
                covers.Add(cover);
                cover.MouseMove += OnMouseMove;
                // Alt+F4 or a system close on one display should dismiss all covers.
                cover.FormClosed += delegate { Restore(); };
                show(cover);
                if (!active) break;
            }
        }
        catch
        {
            Restore();
            throw;
        }
    }

    private void OnMouseMove(object sender, MouseEventArgs e)
    {
        PointerMoved(((Form)sender).PointToScreen(e.Location));
    }

    internal void PointerMoved(Point position)
    {
        // Showing a window can send WM_MOUSEMOVE even when the pointer stayed still.
        if (position != initialPointer) Restore();
    }

    internal void Restore()
    {
        if (!active) return;
        active = false;
        setCursorHidden(false);
        foreach (var cover in covers) cover.Dispose();
        covers.Clear();
    }

    public void Dispose()
    {
        Restore();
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
    }
}
