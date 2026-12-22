#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>

static const EventHotKeyID shortcut = { 'BlSc', 1 };

@interface BlackView : NSView
@end
@implementation BlackView
- (void)drawRect:(NSRect)dirtyRect {
    [NSColor.blackColor setFill];
    NSRectFill(dirtyRect);
}
@end

@interface BlackScreen : NSObject <NSApplicationDelegate>
@property(strong) NSStatusItem *status;
@property(strong) NSMutableArray<NSPanel *> *covers;
@property(strong) NSTimer *timer;
@property NSPoint initialPointer;
@property CGDirectDisplayID cursorDisplay;
@property EventHotKeyRef key;
@property EventHandlerRef handler;
@property BOOL pressed;
- (OSStatus)registerShortcut;
- (void)toggle;
- (void)restore;
@end

static OSStatus handleKey(EventHandlerCallRef next, EventRef event, void *context) {
    (void)next;
    EventHotKeyID key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                          sizeof(key), NULL, &key) != noErr ||
        key.signature != shortcut.signature || key.id != shortcut.id)
        return eventNotHandledErr;

    BlackScreen *app = (__bridge BlackScreen *)context;
    BOOL down = GetEventKind(event) == kEventHotKeyPressed;
    if (down && !app.pressed)
        [app toggle];
    app.pressed = down;
    return noErr;
}

@implementation BlackScreen
- (OSStatus)registerShortcut {
    const EventTypeSpec events[] = {
        { kEventClassKeyboard, kEventHotKeyPressed },
        { kEventClassKeyboard, kEventHotKeyReleased }
    };
    EventTargetRef target = GetApplicationEventTarget();
    OSStatus result = InstallEventHandler(target, handleKey, 2, events,
                                          (__bridge void *)self, &_handler);
    if (result != noErr)
        return result;
    return RegisterEventHotKey(kVK_ANSI_B, controlKey | optionKey, shortcut,
                               target, kEventHotKeyExclusive, &_key);
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    OSStatus result = [self registerShortcut];
    if (result != noErr) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not register Control+Option+B";
        alert.informativeText = [NSString stringWithFormat:
            @"Another app may be using this shortcut. Free it and reopen Black Screen. (Error %d)",
            (int)result];
        [alert runModal];
        [NSApp terminate:nil];
        return;
    }

    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.status.button.image = [NSImage imageWithSystemSymbolName:@"display"
                                        accessibilityDescription:@"Black Screen"];
    self.status.button.toolTip = @"Black Screen (Control+Option+B)";
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Black Screen"];
    [menu addItemWithTitle:@"Quit Black Screen" action:@selector(terminate:) keyEquivalent:@"q"];
    self.status.menu = menu;
}

- (void)toggle {
    if (self.covers.count) {
        [self restore];
        return;
    }

    NSArray<NSScreen *> *screens = NSScreen.screens;
    if (!screens.count) return;
    self.initialPointer = NSEvent.mouseLocation;
    self.covers = [NSMutableArray array];
    CGDirectDisplayID display = CGMainDisplayID();
    if (CGDisplayHideCursor(display) == kCGErrorSuccess)
        self.cursorDisplay = display;

    for (NSScreen *screen in screens) {
        // A nonactivating panel can cover full-screen Spaces without switching apps.
        NSPanel *panel = [[NSPanel alloc] initWithContentRect:screen.frame
            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
            backing:NSBackingStoreBuffered defer:NO];
        panel.hidesOnDeactivate = NO;
        panel.hasShadow = NO;
        panel.opaque = YES;
        panel.backgroundColor = NSColor.blackColor;
        panel.contentView = [[BlackView alloc] initWithFrame:panel.contentView.bounds];
        panel.level = CGWindowLevelForKey(kCGScreenSaverWindowLevelKey);
        panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
            NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
        [panel setFrame:screen.frame display:YES];
        [self.covers addObject:panel];
        [panel orderFrontRegardless];
    }
    // Sample only while covered. No global input monitor or Accessibility permission.
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60 target:self
        selector:@selector(checkPointer:) userInfo:nil repeats:YES];
}

- (void)checkPointer:(NSTimer *)timer {
    (void)timer;
    if (!NSEqualPoints(self.initialPointer, NSEvent.mouseLocation))
        [self restore];
}

- (void)restore {
    [self.timer invalidate];
    self.timer = nil;
    for (NSPanel *panel in self.covers)
        [panel orderOut:nil];
    self.covers = nil;
    if (self.cursorDisplay) {
        CGDisplayShowCursor(self.cursorDisplay);
        self.cursorDisplay = 0;
    }
}

- (void)applicationDidChangeScreenParameters:(NSNotification *)notification {
    (void)notification;
    [self restore];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [self restore];
    if (self.key) UnregisterEventHotKey(self.key);
    if (self.handler) RemoveEventHandler(self.handler);
}
@end

#ifndef BLACK_SCREEN_TEST
int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) BlackScreen *delegate = [[BlackScreen alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
#endif
