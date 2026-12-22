// Only run on a disposable macOS runner. Never move the host's mouse.
#define BLACK_SCREEN_TEST
#import "BlackScreen.m"
#include <assert.h>

static void sendKey(UInt32 kind) {
    EventRef event = NULL;
    assert(CreateEvent(NULL, kEventClassKeyboard, kind, GetCurrentEventTime(),
                       kEventAttributeNone, &event) == noErr);
    assert(SetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID,
                             sizeof(shortcut), &shortcut) == noErr);
    assert(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr);
    ReleaseEvent(event);
}

static void verifyCovers(BlackScreen *app) {
    assert(app.covers.count && app.covers.count == NSScreen.screens.count);
    assert(app.cursorDisplay && app.timer.valid);
    for (NSUInteger i = 0; i < app.covers.count; ++i) {
        NSPanel *panel = app.covers[i];
        assert(panel.visible && panel.opaque && !panel.hasShadow);
        assert(NSEqualRects(panel.frame, NSScreen.screens[i].frame));
        assert(panel.level == CGWindowLevelForKey(kCGScreenSaverWindowLevelKey));
        NSView *view = panel.contentView;
        NSBitmapImageRep *image = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
        [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
        assert(image.pixelsWide > 0 && image.pixelsHigh > 0);
        for (NSInteger x = 0; x < image.pixelsWide; x += 32) {
            for (NSInteger y = 0; y < image.pixelsHigh; y += 32) {
                NSColor *color = [[image colorAtX:x y:y] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
                assert(color.alphaComponent == 1 && color.redComponent < 0.001 &&
                       color.blueComponent < 0.001 && color.greenComponent < 0.001);
            }
        }
        NSLog(@"Black panel %ld x %ld", (long)image.pixelsWide, (long)image.pixelsHigh);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication.sharedApplication finishLaunching];
        BlackScreen *app = [[BlackScreen alloc] init];
        assert([app registerShortcut] == noErr);
        sendKey(kEventHotKeyPressed);
        sendKey(kEventHotKeyPressed);
        sendKey(kEventHotKeyReleased);
        [app checkPointer:app.timer];
        verifyCovers(app);
        sendKey(kEventHotKeyPressed);
        sendKey(kEventHotKeyReleased);
        assert(!app.covers && !app.cursorDisplay && !app.timer);
        sendKey(kEventHotKeyPressed);
        sendKey(kEventHotKeyReleased);
        verifyCovers(app);
        NSPoint p = NSEvent.mouseLocation;
        app.initialPointer = NSMakePoint(p.x + 1, p.y);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        assert(!app.covers && !app.cursorDisplay && !app.timer);
        sendKey(kEventHotKeyPressed);
        [app applicationWillTerminate:nil];
        assert(!app.covers && !app.cursorDisplay && !app.timer);
        NSLog(@"PASS: registration, repeat, release, toggle, pointer delta, cleanup");
    }
    return 0;
}
