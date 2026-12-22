#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/Xfixes.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv)
{
    assert(argc == 2);
    Display *display = XOpenDisplay(NULL);
    assert(display);
    Window root = DefaultRootWindow(display);
    if (strcmp(argv[1], "setup") == 0) {
        XSetWindowBackground(display, root, 0xcc4444);
        XClearWindow(display, root);
    }
    int black = strcmp(argv[1], "black") == 0;
    XImage *image = XGetImage(display, root, 0, 0, 800, 600, AllPlanes, ZPixmap);
    assert(image);
    for (int y = 0; y < image->height; ++y)
        for (int x = 0; x < image->width; ++x)
            assert((XGetPixel(image, x, y) & 0xffffff) == (black ? 0 : 0xcc4444));
    XDestroyImage(image);
    XFixesCursorImage *cursor = XFixesGetCursorImage(display);
    assert(cursor);
    int visible = 0;
    for (int i = 0; i < cursor->width * cursor->height; ++i)
        visible |= (cursor->pixels[i] >> 24) != 0;
    assert(visible == !black);
    XFree(cursor);
    XCloseDisplay(display);
    printf("X11: all 480000 pixels %s; cursor %s.\n", black ? "black" : "restored",
           visible ? "visible" : "hidden");
}
