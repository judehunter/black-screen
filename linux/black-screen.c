#include <gtk/gtk.h>
#include <gdk/gdkx.h>
#include <gdk/gdkwayland.h>
#include <glib-unix.h>
#include <X11/XKBlib.h>
#include <X11/keysym.h>

static GApplication *app;
static GdkDisplay *display;
static GSList *covers;
static GtkWidget *pointer_window;
static double initial_x, initial_y;
static KeyCode shortcut;
static gboolean pressed;

static void restore(void)
{
    pointer_window = NULL;
    g_slist_free_full(g_steal_pointer(&covers), (GDestroyNotify)gtk_widget_destroy);
}

static void monitors_changed(GdkScreen *screen, gpointer data)
{
    (void)screen;
    (void)data;
    restore();
}

static gboolean paint(GtkWidget *widget, cairo_t *cr, gpointer data)
{
    (void)widget;
    (void)data;
    cairo_set_source_rgb(cr, 0, 0, 0);
    cairo_paint(cr);
    return TRUE;
}

static gboolean pointer_event(GtkWidget *window, GdkEvent *event, gpointer data)
{
    (void)data;
    double x, y;
    if (GDK_IS_X11_DISPLAY(display)) {
        gdk_event_get_root_coords(event, &x, &y);
    } else {
        // Wayland only supplies local coordinates, starting with pointer enter.
        gdk_event_get_coords(event, &x, &y);
        if (!pointer_window) {
            pointer_window = window;
            initial_x = x;
            initial_y = y;
            return TRUE;
        }
        if (window != pointer_window) {
            restore();
            return TRUE;
        }
    }
    // Both backends may generate motion events when a surface first appears.
    if (x != initial_x || y != initial_y)
        restore();
    return TRUE;
}

static gboolean close_cover(GtkWidget *window, GdkEvent *event, gpointer data)
{
    (void)window;
    (void)event;
    (void)data;
    restore();
    return TRUE;
}

static void toggle(void)
{
    if (covers) {
        restore();
        return;
    }

    gboolean x11 = GDK_IS_X11_DISPLAY(display);
    if (x11) {
        GdkSeat *seat = gdk_display_get_default_seat(display);
        gdk_device_get_position_double(gdk_seat_get_pointer(seat), NULL, &initial_x, &initial_y);
    }
    GdkCursor *cursor = gdk_cursor_new_for_display(display, GDK_BLANK_CURSOR);
    for (int i = 0; i < gdk_display_get_n_monitors(display); ++i) {
        GtkWidget *widget = gtk_window_new(x11 ? GTK_WINDOW_POPUP : GTK_WINDOW_TOPLEVEL);
        GtkWindow *window = GTK_WINDOW(widget);
        covers = g_slist_prepend(covers, widget);
        gtk_window_set_title(window, "Black Screen");
        gtk_window_set_decorated(window, FALSE);
        gtk_window_set_skip_taskbar_hint(window, TRUE);
        gtk_widget_set_app_paintable(widget, TRUE);
        gtk_widget_add_events(widget, GDK_POINTER_MOTION_MASK | GDK_ENTER_NOTIFY_MASK);
        g_signal_connect(widget, "draw", G_CALLBACK(paint), NULL);
        g_signal_connect(widget, "delete-event", G_CALLBACK(close_cover), NULL);
        g_signal_connect(widget, "enter-notify-event", G_CALLBACK(pointer_event), NULL);
        g_signal_connect(widget, "motion-notify-event", G_CALLBACK(pointer_event), NULL);
        if (x11) {
            // Bypass the window manager so panels and reserved work areas don't shrink us.
            GdkRectangle r;
            gdk_monitor_get_geometry(gdk_display_get_monitor(display, i), &r);
            gtk_window_move(window, r.x, r.y);
            gtk_window_set_default_size(window, r.width, r.height);
        } else {
            gtk_window_fullscreen_on_monitor(window, gtk_widget_get_screen(widget), i);
        }
        gtk_widget_realize(widget);
        gdk_window_set_cursor(gtk_widget_get_window(widget), cursor);
        gtk_widget_show(widget);
    }
    g_object_unref(cursor);
}

static GdkFilterReturn hotkey(GdkXEvent *raw, GdkEvent *event, gpointer data)
{
    (void)event;
    (void)data;
    XEvent *x = raw;
    if ((x->type != KeyPress && x->type != KeyRelease) ||
        x->xkey.keycode != shortcut || x->xkey.window != DefaultRootWindow(x->xkey.display))
        return GDK_FILTER_CONTINUE;
    gboolean down = x->type == KeyPress;
    if (down && !pressed)
        toggle();
    pressed = down;
    return GDK_FILTER_REMOVE;
}

static gboolean grab_shortcut(void)
{
    Display *dpy = gdk_x11_display_get_xdisplay(display);
    Bool detectable;
    if (!XkbSetDetectableAutoRepeat(dpy, True, &detectable) || !detectable)
        return FALSE;
    shortcut = XKeysymToKeycode(dpy, XK_b);
    if (!shortcut)
        return FALSE;

    // Grab each combination of Caps, Num and Scroll Lock without stealing other shortcuts.
    unsigned int locks = LockMask;
    XModifierKeymap *map = XGetModifierMapping(dpy);
    KeyCode num = XKeysymToKeycode(dpy, XK_Num_Lock);
    KeyCode scroll = XKeysymToKeycode(dpy, XK_Scroll_Lock);
    for (int i = 0; i < 8 * map->max_keypermod; ++i) {
        KeyCode code = map->modifiermap[i];
        if (code && (code == num || code == scroll))
            locks |= 1U << (i / map->max_keypermod);
    }
    XFreeModifiermap(map);
    gdk_x11_display_error_trap_push(display);
    for (unsigned int mask = locks;; mask = (mask - 1) & locks) {
        XGrabKey(dpy, shortcut, ControlMask | Mod1Mask | mask, DefaultRootWindow(dpy),
                 False, GrabModeAsync, GrabModeAsync);
        if (!mask)
            break;
    }
    if (gdk_x11_display_error_trap_pop(display))
        return FALSE;
    gdk_window_add_filter(NULL, hotkey, NULL);
    return TRUE;
}

static gboolean quit(gpointer data)
{
    (void)data;
    restore();
    g_application_quit(app);
    return G_SOURCE_REMOVE;
}

static int command(GApplication *application, GApplicationCommandLine *line, gpointer data)
{
    (void)data;
    int argc;
    g_auto(GStrv) args = g_application_command_line_get_arguments(line, &argc);
    const char *action = argc > 1 ? args[1] : "start";
    if (argc > 2 || (!g_str_equal(action, "toggle") && !g_str_equal(action, "start") &&
                     !g_str_equal(action, "quit") && !g_str_equal(action, "restore"))) {
        g_application_command_line_printerr(line, "Usage: black-screen [toggle|restore|quit]\n");
        return 2;
    }
    if (g_str_equal(action, "quit") || g_str_equal(action, "restore")) {
        restore();
        if (display && g_str_equal(action, "quit"))
            g_application_quit(application);
        return 0;
    }
    if (display) {
        if (g_str_equal(action, "toggle"))
            toggle();
        else
            g_application_command_line_print(line, "Black Screen is already running.\n");
        return 0;
    }
    if (!gtk_init_check(NULL, NULL)) {
        g_application_command_line_printerr(line, "Cannot open the graphical desktop.\n");
        return 1;
    }
    display = gdk_display_get_default();
    if (GDK_IS_WAYLAND_DISPLAY(display) && g_str_equal(action, "start")) {
        g_application_command_line_print(line,
            "Wayland: bind Ctrl+Alt+B to the full path of black-screen followed by toggle.\n");
        return 0;
    }
    if (g_str_equal(action, "start") && !grab_shortcut()) {
        g_application_command_line_printerr(line,
            "Cannot register Ctrl+Alt+B. Free the shortcut or bind it to black-screen toggle.\n");
        return 1;
    }
    g_application_hold(application);
    g_signal_connect(gdk_display_get_default_screen(display), "monitors-changed",
                     G_CALLBACK(monitors_changed), NULL);
    if (g_str_equal(action, "toggle"))
        toggle();
    else
        g_application_command_line_print(line, "Ctrl+Alt+B ready. Run black-screen quit to exit.\n");
    return 0;
}

int main(int argc, char **argv)
{
    // GApplication uses the user's session bus for atomic startup and command forwarding.
    g_autoptr(GDBusConnection) bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) {
        g_printerr("Black Screen requires a desktop D-Bus session.\n");
        return 1;
    }
    gdk_set_allowed_backends("wayland,x11");
    app = g_application_new("io.github.judehunter.BlackScreen", G_APPLICATION_HANDLES_COMMAND_LINE);
    g_signal_connect(app, "command-line", G_CALLBACK(command), NULL);
    g_unix_signal_add(SIGINT, quit, NULL);
    g_unix_signal_add(SIGTERM, quit, NULL);
    int result = g_application_run(app, argc, argv);
    g_object_unref(app);
    return result;
}
