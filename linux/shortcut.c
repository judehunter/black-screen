#include "shortcut.h"
#include <X11/XKBlib.h>
#include <X11/keysym.h>
#include <errno.h>
#include <string.h>

#define DEFAULT_SHORTCUT "Ctrl+Alt+B"

typedef struct {
    char name[32];
    KeyCode key;
    unsigned int modifiers, locks;
} Binding;

static Binding active;

static gboolean parse(const char *text, Binding *binding)
{
    g_auto(GStrv) parts = g_strsplit(text, "+", 5);
    int count = g_strv_length(parts);
    if (count < 3 || count > 4)
        return FALSE;
    for (int i = 0; i < count - 1; ++i) {
        const char *part = parts[i];
        unsigned int flag;
        if (!g_ascii_strcasecmp(part, "Ctrl")) flag = ControlMask;
        else if (!g_ascii_strcasecmp(part, "Alt")) flag = Mod1Mask;
        else if (!g_ascii_strcasecmp(part, "Shift")) flag = ShiftMask;
        else return FALSE;
        if (binding->modifiers & flag)
            return FALSE;
        binding->modifiers |= flag;
    }

    char *key = parts[count - 1];
    key[0] = g_ascii_toupper(key[0]);
    KeySym symbol;
    if (strlen(key) == 1 && g_ascii_isalnum(key[0])) {
        symbol = g_ascii_tolower(key[0]);
    } else {
        // Ctrl+Alt+Fn is reserved for Linux virtual consoles.
        if ((binding->modifiers & (ControlMask | Mod1Mask)) == (ControlMask | Mod1Mask))
            return FALSE;
        symbol = XStringToKeysym(key);
        if (symbol < XK_F1 || symbol > XK_F12 || !g_str_equal(key, XKeysymToString(symbol)))
            return FALSE;
    }
    binding->key = XKeysymToKeycode(GDK_DISPLAY_XDISPLAY(gdk_display_get_default()), symbol);
    g_snprintf(binding->name, sizeof binding->name, "%s%s%s%s",
               binding->modifiers & ControlMask ? "Ctrl+" : "",
               binding->modifiers & Mod1Mask ? "Alt+" : "",
               binding->modifiers & ShiftMask ? "Shift+" : "", key);
    return binding->key != 0;
}

static unsigned int lock_masks(Display *dpy)
{
    unsigned int locks = LockMask;
    XModifierKeymap *map = XGetModifierMapping(dpy);
    if (!map)
        return locks;
    KeyCode num = XKeysymToKeycode(dpy, XK_Num_Lock);
    KeyCode scroll = XKeysymToKeycode(dpy, XK_Scroll_Lock);
    for (int i = 0; i < 8 * map->max_keypermod; ++i) {
        KeyCode code = map->modifiermap[i];
        if (code && (code == num || code == scroll))
            locks |= 1U << (i / map->max_keypermod);
    }
    XFreeModifiermap(map);
    return locks & ~(ControlMask | Mod1Mask | ShiftMask);
}

// Reserve all lock-key variants. On a partial conflict release only this client's new grabs.
static gboolean grab(const Binding *binding, gboolean acquire)
{
    GdkDisplay *display = gdk_display_get_default();
    Display *dpy = GDK_DISPLAY_XDISPLAY(display);
    gdk_x11_display_error_trap_push(display);
    for (unsigned int mask = binding->locks;; mask = (mask - 1) & binding->locks) {
        unsigned int mods = binding->modifiers | mask;
        if (acquire)
            XGrabKey(dpy, binding->key, mods, DefaultRootWindow(dpy), False, GrabModeAsync, GrabModeAsync);
        else
            XUngrabKey(dpy, binding->key, mods, DefaultRootWindow(dpy));
        if (!mask)
            break;
    }
    return gdk_x11_display_error_trap_pop(display) == 0;
}

void shortcut_release(void)
{
    if (active.key)
        grab(&active, FALSE);
    active = (Binding){0};
}

gboolean shortcut_matches(const XKeyEvent *event)
{
    return active.key && event->keycode == active.key &&
           event->window == DefaultRootWindow(event->display);
}

int shortcut_command(GApplicationCommandLine *line, const char *choice, gboolean start)
{
    if (!choice && active.key) {
        g_application_command_line_print(line, "%sShortcut: %s\n",
            start ? "Black Screen is already running. " : "", active.name);
        return 0;
    }
    g_autofree char *dir = g_build_filename(g_get_user_config_dir(), "black-screen", NULL);
    g_autofree char *path = g_build_filename(dir, "shortcut", NULL);
    g_autofree char *saved = NULL;
    g_autoptr(GError) error = NULL;
    const char *text = DEFAULT_SHORTCUT;
    if (choice) {
        if (!g_str_equal(choice, "reset"))
            text = choice;
    } else if (g_file_get_contents(path, &saved, NULL, &error)) {
        text = g_strstrip(saved);
    } else if (!g_error_matches(error, G_FILE_ERROR, G_FILE_ERROR_NOENT)) {
        g_application_command_line_printerr(line, "Cannot read shortcut: %s\n", error->message);
        return 1;
    }

    Binding next = {0};
    if (!parse(text, &next)) {
        if (choice) {
            g_application_command_line_printerr(line,
                "Use two or three of Ctrl, Alt, Shift and A-Z, 0-9 or F1-F12. "
                "Ctrl+Alt+Fn is reserved. Example: Ctrl+Shift+F8\n");
            return 2;
        }
        g_application_command_line_printerr(line, "Invalid saved shortcut. Using " DEFAULT_SHORTCUT
            "; run black-screen shortcut reset to repair it.\n");
        next = (Binding){0};
        if (!parse(DEFAULT_SHORTCUT, &next))
            return 1;
    }
    if (!choice && !start) {
        g_application_command_line_print(line, "Shortcut: %s (not registered)\n", next.name);
        return 0;
    }

    Display *dpy = GDK_DISPLAY_XDISPLAY(gdk_display_get_default());
    Bool detectable;
    if (!XkbSetDetectableAutoRepeat(dpy, True, &detectable) || !detectable) {
        g_application_command_line_printerr(line,
            "X11 repeat protection unavailable. Bind black-screen toggle in desktop settings.\n");
        return 1;
    }
    gboolean changed = active.key != next.key || active.modifiers != next.modifiers;
    next.locks = changed ? lock_masks(dpy) : active.locks;
    if (changed && !grab(&next, TRUE)) {
        grab(&next, FALSE);
        g_application_command_line_printerr(line,
            "Cannot register %s. Free it or choose another with black-screen shortcut KEY.\n", next.name);
        return 1;
    }
    if (choice && (g_mkdir_with_parents(dir, 0700) != 0 ||
                   !g_file_set_contents_full(path, next.name, -1, G_FILE_SET_CONTENTS_CONSISTENT, 0600, &error))) {
        const char *reason = error ? error->message : g_strerror(errno);
        g_application_command_line_printerr(line, "Shortcut not changed: %s\n", reason);
        if (changed)
            grab(&next, FALSE);
        return 1;
    }
    if (changed)
        shortcut_release();
    active = next;
    if (start)
        g_application_command_line_print(line, "%s ready. Run black-screen quit to exit.\n", active.name);
    else
        g_application_command_line_print(line, "Saved shortcut: %s\n", active.name);
    return 0;
}
