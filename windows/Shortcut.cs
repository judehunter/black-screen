using System;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

internal sealed class Shortcut : IDisposable
{
    internal const string Default = "Ctrl+Alt+B";
    internal static readonly string[] Modifiers = { "Ctrl+Alt", "Ctrl+Shift", "Alt+Shift", "Ctrl+Alt+Shift" };
    // F12 is reserved for the Windows debugger.
    internal static readonly string[] KeyNames =
        ("A B C D E F G H I J K L M N O P Q R S T U V W X Y Z " +
         "0 1 2 3 4 5 6 7 8 9 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11").Split(' ');
    private const int ModAlt = 1, ModControl = 2, ModShift = 4, ModNoRepeat = 0x4000;

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr window, int id, int modifiers, Keys key);

    [DllImport("user32.dll")]
    private static extern bool UnregisterHotKey(IntPtr window, int id);

    private readonly string path;
    private readonly Func<int, int, Keys, bool> register;
    private readonly Action<int> unregister;
    internal int Id { get; private set; }
    internal string Current { get; private set; }

    internal Shortcut(IntPtr window) : this(
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                     "BlackScreen", "shortcut.txt"),
        (id, flags, key) => RegisterHotKey(window, id, flags, key),
        id => UnregisterHotKey(window, id)) { }

    internal Shortcut(string path, Func<int, int, Keys, bool> register, Action<int> unregister)
    {
        this.path = path;
        this.register = register;
        this.unregister = unregister;
    }

    internal void Load()
    {
        string value = Default;
        try { value = File.ReadAllText(path).Trim(); }
        catch (FileNotFoundException) { }
        catch (DirectoryNotFoundException) { }
        Change(value, false);
    }

    internal void Change(string value, bool save = true)
    {
        int split = value.LastIndexOf('+');
        string modifiers = split < 0 ? "" : value.Substring(0, split);
        string key = value.Substring(split + 1);
        if (Array.IndexOf(Modifiers, modifiers) < 0 || Array.IndexOf(KeyNames, key) < 0)
            throw new InvalidDataException("Invalid shortcut. Choose two or more modifiers and a supported key.");

        int flags = ModNoRepeat;
        if (modifiers.Contains("Ctrl")) flags |= ModControl;
        if (modifiers.Contains("Alt")) flags |= ModAlt;
        if (modifiers.Contains("Shift")) flags |= ModShift;
        Keys code = (Keys)Enum.Parse(typeof(Keys), Char.IsDigit(key[0]) ? "D" + key : key);

        // Keep the old registration live until both the grab and the disk write succeed.
        int next = Id == 1 ? 2 : 1;
        bool changed = Current != value;
        if (changed && !register(next, flags, code))
            throw new Win32Exception(Marshal.GetLastWin32Error(),
                "Could not register " + value + ". Another app may be using it.");
        try
        {
            if (save) Save(value);
        }
        catch
        {
            if (changed) unregister(next);
            throw;
        }
        if (!changed) return;
        if (Id != 0) unregister(Id);
        Id = next;
        Current = value;
    }

    private void Save(string value)
    {
        string directory = Path.GetDirectoryName(path);
        Directory.CreateDirectory(directory);
        string temporary = Path.Combine(directory, Path.GetRandomFileName());
        try
        {
            File.WriteAllText(temporary, value);
            if (File.Exists(path)) File.Replace(temporary, path, null);
            else File.Move(temporary, path);
        }
        finally { File.Delete(temporary); }
    }

    public void Dispose()
    {
        if (Id != 0) unregister(Id);
        Id = 0;
        Current = null;
    }
}

internal sealed class ShortcutDialog : Form
{
    private readonly ComboBox modifiers = new ComboBox {
        AccessibleName = "Modifiers", DropDownStyle = ComboBoxStyle.DropDownList, Width = 150 };
    private readonly ComboBox key = new ComboBox {
        AccessibleName = "Key", DropDownStyle = ComboBoxStyle.DropDownList, Width = 80 };

    internal ShortcutDialog(Shortcut shortcut)
    {
        Text = "Black Screen shortcut";
        Font = SystemFonts.MessageBoxFont;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        StartPosition = FormStartPosition.CenterScreen;
        MaximizeBox = MinimizeBox = false;
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;
        var layout = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Padding = new Padding(12),
            FlowDirection = FlowDirection.TopDown };
        var choices = new FlowLayoutPanel { AutoSize = true, WrapContents = false };
        var buttons = new FlowLayoutPanel { AutoSize = true, WrapContents = false };
        var reset = new Button { Text = "&Reset", AutoSize = true };
        var save = new Button { Text = "&Save", AutoSize = true };
        var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
        modifiers.Items.AddRange(Shortcut.Modifiers);
        key.Items.AddRange(Shortcut.KeyNames);
        SelectShortcut(shortcut.Current ?? Shortcut.Default);
        reset.Click += delegate { SelectShortcut(Shortcut.Default); };
        save.Click += delegate
        {
            try
            {
                shortcut.Change(modifiers.Text + "+" + key.Text);
                DialogResult = DialogResult.OK;
            }
            catch (Exception error)
            {
                MessageBox.Show(this, error.Message, "Shortcut not changed",
                                MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        };
        AcceptButton = save;
        CancelButton = cancel;
        choices.Controls.AddRange(new Control[] { modifiers, key });
        buttons.Controls.AddRange(new Control[] { reset, save, cancel });
        layout.Controls.AddRange(new Control[] {
            new Label { Text = "Choose the global toggle shortcut:", AutoSize = true }, choices, buttons });
        Controls.Add(layout);
    }

    private void SelectShortcut(string value)
    {
        int split = value.LastIndexOf('+');
        modifiers.SelectedItem = value.Substring(0, split);
        key.SelectedItem = value.Substring(split + 1);
    }
}
