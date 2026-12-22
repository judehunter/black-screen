// Opt in only on a spare graphical session: the test briefly covers every screen.
#define BLACK_SCREEN_TEST
#import "BlackScreen.m"
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static void sendKey(BlackScreen *app, UInt32 kind) {
    EventHotKeyID shortcut = { BlackScreenSignature, app.shortcut.identifier };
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

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1], "--allow-blackout") != 0) {
        fprintf(stderr, "Use --allow-blackout in a spare Mac session to run this display test.\n");
        return 2;
    }
    // Exit even if AppKit stops processing the timer while the displays are covered.
    alarm(10);
    @autoreleasepool {
        [NSApplication.sharedApplication finishLaunching];
        BlackScreen *app = [[BlackScreen alloc] init];
        assert([app installHandler] == noErr);
        NSURL *directory = [NSURL fileURLWithPath:
            [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        app.shortcut = [[Shortcut alloc] initWithDirectory:directory];
        NSError *error = nil;
        assert([app.shortcut load:&error]);
        assert([app.shortcut.current isEqualToString:@"Control+Option+B"]);
        sendKey(app, kEventHotKeyPressed);
        sendKey(app, kEventHotKeyPressed);
        sendKey(app, kEventHotKeyReleased);
        [app checkPointer:app.timer];
        verifyCovers(app);
        sendKey(app, kEventHotKeyPressed);
        sendKey(app, kEventHotKeyReleased);
        assert(!app.covers && !app.cursorDisplay && !app.timer);
        NSString *custom = @"Control+Shift+J";
        assert([app.shortcut apply:custom save:YES error:&error]);
        assert(![app.shortcut apply:@"B" save:YES error:&error]);
        assert([app.shortcut.current isEqualToString:custom]);
        [app.shortcut invalidate];
        app.shortcut = [[Shortcut alloc] initWithDirectory:directory];
        assert([app.shortcut load:&error]);
        assert([app.shortcut.current isEqualToString:custom]);
        Shortcut *duplicate = [[Shortcut alloc] initWithDirectory:directory];
        assert(![duplicate load:&error]);
        sendKey(app, kEventHotKeyPressed);
        sendKey(app, kEventHotKeyReleased);
        verifyCovers(app);
        NSPoint p = NSEvent.mouseLocation;
        app.initialPointer = NSMakePoint(p.x + 1, p.y);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        assert(!app.covers && !app.cursorDisplay && !app.timer);
        sendKey(app, kEventHotKeyPressed);
        [app applicationWillTerminate:[NSNotification notificationWithName:NSApplicationWillTerminateNotification
                                                                  object:NSApp]];
        assert(!app.covers && !app.cursorDisplay && !app.timer);
        assert([[NSFileManager defaultManager] removeItemAtURL:directory error:&error]);
        NSLog(@"PASS: registration, persistence, invalid input, conflict, repeat, toggle, pointer delta, cleanup");
    }
    return 0;
}
