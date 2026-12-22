#pragma once

#include <gtk/gtk.h>
#include <gdk/gdkx.h>

// Pass NULL to read the saved binding; "reset" selects the default.
int shortcut_command(GApplicationCommandLine *line, const char *choice, gboolean start);
void shortcut_release(void);
gboolean shortcut_matches(const XKeyEvent *key);
