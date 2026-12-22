#include "shortcut.h"
#include <gdk/gdkwayland.h>
#include <glib-unix.h>

static GApplication *app;
static GdkDisplay *display;
static GSList *covers;
static GtkWidget *pointer_window;
static double initial_x, initial_y;
static unsigned int pressed;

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
    if (x->type == KeyRelease && x->xkey.keycode == pressed) {
        pressed = 0;
        return GDK_FILTER_REMOVE;
    }
    if (x->type != KeyPress || !shortcut_matches(&x->xkey))
        return GDK_FILTER_CONTINUE;
    if (pressed != x->xkey.keycode)
        toggle();
    pressed = x->xkey.keycode;
    return GDK_FILTER_REMOVE;
}

static gboolean quit(gpointer data)
{
    (void)data;
    restore();
    g_application_quit(app);
    return G_SOURCE_REMOVE;
}

static const char usage[] =
    "Usage: black-screen [toggle|restore|quit]\n"
    "       black-screen shortcut [KEY|reset]  (X11 only; example: Ctrl+Shift+J)\n"
    "X11: run without arguments to listen. Wayland: bind black-screen toggle in desktop settings.\n";

static int command(GApplication *application, GApplicationCommandLine *line, gpointer data)
{
    (void)data;
    int argc;
    g_auto(GStrv) args = g_application_command_line_get_arguments(line, &argc);
    const char *action = argc > 1 ? args[1] : "start";
    gboolean configure = g_str_equal(action, "shortcut");
    gboolean start = g_str_equal(action, "start");
    if (argc > (configure ? 3 : 2) || (!configure && !start && !g_str_equal(action, "toggle") &&
        !g_str_equal(action, "quit") && !g_str_equal(action, "restore"))) {
        g_application_command_line_printerr(line, "%s", usage);
        return 2;
    }
    if (g_str_equal(action, "quit") || g_str_equal(action, "restore")) {
        restore();
        if (display && g_str_equal(action, "quit"))
            g_application_quit(application);
        return 0;
    }
    gboolean first = display == NULL;
    if (first && !gtk_init_check(NULL, NULL)) {
        g_application_command_line_printerr(line, "Cannot open the graphical desktop.\n");
        return 1;
    }
    display = gdk_display_get_default();
    if (start || configure) {
        if (GDK_IS_WAYLAND_DISPLAY(display)) {
            g_application_command_line_print(line,
                "Wayland: choose the shortcut in desktop settings; bind the absolute path of black-screen followed by toggle.\n");
            return configure && argc == 3 ? 2 : 0;
        }
        int status = shortcut_command(line, argc == 3 ? args[2] : NULL, start);
        if (!status && first && configure && argc == 3)
            g_application_command_line_print(line, "Run black-screen to activate it.\n");
        if (status || configure || !first)
            return status;
    }
    if (first) {
        g_application_hold(application);
        if (GDK_IS_X11_DISPLAY(display))
            gdk_window_add_filter(NULL, hotkey, NULL);
        g_signal_connect(gdk_display_get_default_screen(display), "monitors-changed",
                         G_CALLBACK(monitors_changed), NULL);
    }
    if (!start)
        toggle();
    return 0;
}

int main(int argc, char **argv)
{
    if (argc == 2 && g_str_equal(argv[1], "--version")) {
        g_print("Black Screen 1.1.0-beta.2\n");
        return 0;
    }
    if (argc == 2 && (g_str_equal(argv[1], "--help") || g_str_equal(argv[1], "-h"))) {
        g_print("%s", usage);
        return 0;
    }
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
    restore();
    shortcut_release();
    g_object_unref(app);
    return result;
}
