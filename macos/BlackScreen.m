#import "Shortcut.h"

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
@property(strong) Shortcut *shortcut;
@property(strong) NSMenuItem *edit;
@property EventHandlerRef handler;
@property BOOL pressed;
- (OSStatus)installHandler;
- (void)toggle;
- (void)restore;
@end

static OSStatus handleKey(EventHandlerCallRef next, EventRef event, void *context) {
    (void)next;
    BlackScreen *app = (__bridge BlackScreen *)context;
    EventHotKeyID key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                          sizeof(key), NULL, &key) != noErr ||
        key.signature != BlackScreenSignature || key.id != app.shortcut.identifier)
        return eventNotHandledErr;

    BOOL down = GetEventKind(event) == kEventHotKeyPressed;
    if (down && !app.pressed && !app.shortcut.editing)
        [app toggle];
    app.pressed = down;
    return noErr;
}

@implementation BlackScreen
- (OSStatus)installHandler {
    const EventTypeSpec events[] = {
        { kEventClassKeyboard, kEventHotKeyPressed },
        { kEventClassKeyboard, kEventHotKeyReleased }
    };
    return InstallEventHandler(GetApplicationEventTarget(), handleKey, 2, events,
                               (__bridge void *)self, &_handler);
}

- (void)updateMenu {
    self.status.button.toolTip = [NSString stringWithFormat:@"Black Screen (%@)", self.shortcut.current];
    self.edit.title = [NSString stringWithFormat:@"Shortcut: %@…", self.shortcut.current];
}

- (void)changeShortcut:(id)sender {
    (void)sender;
    if ([self.shortcut choose]) {
        self.pressed = NO;
        [self updateMenu];
    }
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    OSStatus result = [self installHandler];
    if (result != noErr) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not start Black Screen";
        alert.informativeText = [NSString stringWithFormat:@"Keyboard handler error %d", (int)result];
        [alert runModal];
        [NSApp terminate:nil];
        return;
    }

    NSURL *support = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory
                                                           inDomains:NSUserDomainMask].firstObject;
    self.shortcut = [[Shortcut alloc] initWithDirectory:[support URLByAppendingPathComponent:@"Black Screen"]];
    NSError *error = nil;
    if (![self.shortcut load:&error]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Choose a shortcut or cancel to quit";
        alert.informativeText = error.localizedDescription;
        [alert runModal];
        if (![self.shortcut choose]) {
            [NSApp terminate:nil];
            return;
        }
    }

    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.status.button.image = [NSImage imageWithSystemSymbolName:@"display"
                                        accessibilityDescription:@"Black Screen"];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Black Screen"];
    self.edit = [menu addItemWithTitle:@"Shortcut" action:@selector(changeShortcut:) keyEquivalent:@","];
    self.edit.target = self;
    [self updateMenu];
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
    NSMutableArray<NSPanel *> *panels = [NSMutableArray array];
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
        [panels addObject:panel];
    }
    self.initialPointer = NSEvent.mouseLocation;
    self.covers = panels;
    @try {
        CGDirectDisplayID display = CGMainDisplayID();
        if (CGDisplayHideCursor(display) == kCGErrorSuccess)
            self.cursorDisplay = display;
        for (NSPanel *panel in panels)
            [panel orderFrontRegardless];
        // Sample only while covered. No global input monitor or Accessibility permission.
        self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60 target:self
            selector:@selector(checkPointer:) userInfo:nil repeats:YES];
    } @catch (NSException *exception) {
        [self restore];
        @throw exception;
    }
}

- (void)checkPointer:(NSTimer *)timer {
    (void)timer;
    if (!NSEqualPoints(self.initialPointer, NSEvent.mouseLocation))
        [self restore];
}

- (void)restore {
    [self.timer invalidate];
    self.timer = nil;
    if (self.cursorDisplay) {
        CGDisplayShowCursor(self.cursorDisplay);
        self.cursorDisplay = 0;
    }
    for (NSPanel *panel in self.covers)
        [panel orderOut:nil];
    self.covers = nil;
}

- (void)applicationDidChangeScreenParameters:(NSNotification *)notification {
    (void)notification;
    [self restore];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [self restore];
    [self.shortcut invalidate];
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
