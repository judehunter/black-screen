using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

// No window is shown, no hotkey is registered and the real cursor is never changed.
internal static class Tests
{
    private static void Check(bool ok, string description)
    {
        if (!ok) throw new Exception(description);
    }

    private static void Throws<T>(Action action) where T : Exception
    {
        try { action(); }
        catch (T) { return; }
        throw new Exception("Expected " + typeof(T).Name);
    }

    private static void CheckBlackout()
    {
        var forms = new List<Form>();
        var bounds = new[] { new Rectangle(-320, 0, 320, 240), new Rectangle(0, 0, 400, 300) };
        var mouse = new Point(-12, 10);
        bool hidden = false;
        bool fail = false;
        using (var app = new Blackout(form =>
        {
            Check(form.Bounds == bounds[forms.Count % 2] && form.BackColor == Color.Black &&
                  form.TopMost && form.FormBorderStyle == FormBorderStyle.None, "cover geometry/style");
            forms.Add(form);
            if (fail && forms.Count % 2 == 0) throw new InvalidOperationException();
        }, hide => { Check(hidden != hide, "unbalanced cursor"); hidden = hide; }))
        {
            app.Toggle(mouse, new Rectangle[0]);
            Check(!hidden, "no displays");
            app.Toggle(mouse, bounds);
            app.PointerMoved(mouse);
            Check(hidden && forms.Count == 2, "stationary pointer");
            app.Toggle(mouse, bounds);
            Check(!hidden && forms.TrueForAll(f => f.IsDisposed), "toggle restore");
            app.Toggle(mouse, bounds);
            app.PointerMoved(new Point(mouse.X + 1, mouse.Y));
            Check(!hidden && forms.TrueForAll(f => f.IsDisposed), "pointer restore");
            fail = true;
            Throws<InvalidOperationException>(() => app.Toggle(mouse, bounds));
            Check(!hidden && forms.TrueForAll(f => f.IsDisposed), "partial failure");
            fail = false;
            app.Toggle(mouse, bounds);
            app.Restore();
            app.Restore();
            app.Toggle(mouse, bounds);
        }
        Check(!hidden && forms.TrueForAll(f => f.IsDisposed), "exit cleanup");
        Console.WriteLine("PASS: covers, stationary pointer, both restore paths, failure and exit");
    }

    private static void CheckPicker(Shortcut binding)
    {
        using (var dialog = new ShortcutDialog(binding))
        {
            Check(dialog.ActiveControl is ComboBox, "keyboard starts in picker");
            foreach (Control row in dialog.Controls[0].Controls)
            {
                if (!(row is FlowLayoutPanel)) continue;
                int height = 0;
                foreach (Control item in row.Controls)
                    height = Math.Max(height, item.Height + item.Margin.Vertical);
                Check(row.Height == height, "picker row fits its controls");
            }
            Check(dialog.Selection == Shortcut.Default, "initial picker selection");
            dialog.Selection = "Ctrl+Shift+F8";
            Check(dialog.Selection == "Ctrl+Shift+F8", "changed picker selection");
            dialog.DialogResult = dialog.AcceptButton.DialogResult;
            dialog.ApplySelection();
            Check(!dialog.Visible && binding.Current == "Ctrl+Shift+F8", "picker save");
        }
        using (var dialog = new ShortcutDialog(binding))
        {
            Check(dialog.Selection == "Ctrl+Shift+F8", "reopened picker");
            dialog.ResetSelection();
            Check(dialog.Selection == Shortcut.Default, "picker reset");
            dialog.DialogResult = dialog.CancelButton.DialogResult;
            dialog.ApplySelection();
            Check(!dialog.Visible && binding.Current == "Ctrl+Shift+F8", "picker cancel");
        }
        Console.WriteLine("PASS: unshown picker selection, change, save, reopen, reset and cancel");
    }

    private static void CheckShortcut(string directory)
    {
        var live = new Dictionary<int, Keys>();
        string path = Path.Combine(directory, "shortcut.txt");
        Func<int, int, Keys, bool> register = (id, flags, key) =>
        {
            Check((flags & 0x4000) != 0, "repeat protection");
            if (key == Keys.X) return false;
            live.Add(id, key);
            return true;
        };
        Action<int> release = id => Check(live.Remove(id), "unexpected unregister");
        using (var binding = new Shortcut(path, register, release))
        {
            binding.Load();
            Check(binding.Current == Shortcut.Default && live[binding.Id] == Keys.B, "default");
            CheckPicker(binding);
            Throws<InvalidDataException>(() => binding.Change("B"));
            Throws<Win32Exception>(() => binding.Change("Ctrl+Alt+X"));
            Check(live.Count == 1 && live[binding.Id] == Keys.F8, "keep previous grab");
        }
        using (var binding = new Shortcut(path, register, release))
        {
            binding.Load();
            Check(binding.Current == "Ctrl+Shift+F8", "saved choice");
            binding.Change("Alt+Shift+4");
            Check(live[binding.Id] == Keys.D4, "number key");
            binding.Change(Shortcut.Default);
            Check(File.ReadAllText(path) == Shortcut.Default, "reset");
            File.Delete(path);
            Directory.CreateDirectory(path);
            Throws<IOException>(() => binding.Change("Ctrl+Shift+G"));
            Check(live.Count == 1 && live[binding.Id] == Keys.B, "failed save rollback");
            Directory.Delete(path);
        }
        File.WriteAllText(path, "Ctrl+Delete");
        using (var binding = new Shortcut(path, register, release))
        {
            Throws<InvalidDataException>(binding.Load);
            binding.Change(Shortcut.Default);
        }
        Check(live.Count == 0, "exit unregister");
        Console.WriteLine("PASS: default, custom, persistence, invalid input, conflict, failed save and reset");
    }

    [STAThread]
    private static void Main()
    {
        string dir = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(), Path.GetRandomFileName())).FullName;
        try { CheckBlackout(); CheckShortcut(dir); }
        finally { Directory.Delete(dir, true); }
    }
}
