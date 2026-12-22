#import "Shortcut.h"

static NSString *const defaultShortcut = @"Control+Option+B";

// Carbon uses physical key codes. Label positions using the US keyboard layout.
static NSArray<NSString *> *keys(void) {
    return [@"A B C D E F G H I J K L M N O P Q R S T U V W X Y Z 0 1 2 3 4 5 6 7 8 9 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12"
            componentsSeparatedByString:@" "];
}

static const UInt32 codes[] = {
    kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
    kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
    kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
    kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
    kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
    kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12
};

static NSArray<NSString *> *modifiers(void) {
    return @[@"Control+Option", @"Control+Shift", @"Option+Shift", @"Control+Option+Shift",
             @"Command+Shift", @"Command+Option", @"Command+Control"];
}

static const UInt32 flags[] = {
    controlKey | optionKey, controlKey | shiftKey, optionKey | shiftKey, controlKey | optionKey | shiftKey,
    cmdKey | shiftKey, cmdKey | optionKey, cmdKey | controlKey
};

static NSError *shortcutError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"io.github.judehunter.BlackScreen" code:code
                          userInfo:@{NSLocalizedDescriptionKey:message}];
}

@implementation Shortcut {
    NSURL *_file;
    EventHotKeyRef _key;
}

- (instancetype)initWithDirectory:(NSURL *)directory {
    self = [super init];
    if (self) _file = [directory URLByAppendingPathComponent:@"shortcut.txt"];
    return self;
}

- (void)dealloc {
    if (_key) UnregisterEventHotKey(_key);
}

- (void)invalidate {
    if (_key) UnregisterEventHotKey(_key);
    _key = NULL;
    _identifier = 0;
    _current = nil;
}

- (BOOL)load:(NSError **)error {
    NSError *readError = nil;
    NSString *name = [NSString stringWithContentsOfURL:_file encoding:NSUTF8StringEncoding error:&readError];
    if (!name && !([readError.domain isEqualToString:NSCocoaErrorDomain] &&
                   readError.code == NSFileReadNoSuchFileError)) {
        if (error) *error = readError;
        return NO;
    }
    return [self apply:name ?: defaultShortcut save:NO error:error];
}

- (BOOL)apply:(NSString *)name save:(BOOL)save error:(NSError **)error {
    NSRange plus = [name rangeOfString:@"+" options:NSBackwardsSearch];
    NSUInteger m = plus.location == NSNotFound ? NSNotFound :
        [modifiers() indexOfObject:[name substringToIndex:plus.location]];
    NSUInteger k = plus.location == NSNotFound ? NSNotFound :
        [keys() indexOfObject:[name substringFromIndex:NSMaxRange(plus)]];
    if (m >= sizeof(flags) / sizeof(*flags) || k >= sizeof(codes) / sizeof(*codes)) {
        if (error) *error = shortcutError(1, @"Invalid shortcut. Choose another combination or reset it.");
        return NO;
    }
    BOOL changed = ![name isEqualToString:_current];
    EventHotKeyID next = { BlackScreenSignature, _identifier == 1 ? 2 : 1 };
    EventHotKeyRef candidate = NULL;
    if (changed) {
        OSStatus result = RegisterEventHotKey(codes[k], flags[m], next, GetApplicationEventTarget(),
                                              kEventHotKeyExclusive, &candidate);
        if (result != noErr) {
            if (error) *error = shortcutError(result, [NSString stringWithFormat:
                @"Cannot register %@. Another app may be using it. (Error %d)", name, (int)result]);
            return NO;
        }
    }
    // Keep the old registration until the settings file has been replaced atomically.
    if (save && (![[NSFileManager defaultManager] createDirectoryAtURL:_file.URLByDeletingLastPathComponent
                      withIntermediateDirectories:YES attributes:nil error:error] ||
                 ![name writeToURL:_file atomically:YES encoding:NSUTF8StringEncoding error:error])) {
        if (candidate) UnregisterEventHotKey(candidate);
        return NO;
    }
    if (changed) {
        if (_key) UnregisterEventHotKey(_key);
        _key = candidate;
        _identifier = next.id;
        _current = [name copy];
    }
    return YES;
}

- (BOOL)choose {
    if (_editing) return NO;
    _editing = YES;
    NSString *selection = _current ?: defaultShortcut;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Black Screen shortcut";
    alert.informativeText = @"Choose the global toggle shortcut (US key positions).";
    NSPopUpButton *mods = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 210, 28) pullsDown:NO];
    NSPopUpButton *key = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(215, 0, 80, 28) pullsDown:NO];
    mods.accessibilityLabel = @"Modifiers";
    key.accessibilityLabel = @"Key";
    [mods addItemsWithTitles:modifiers()];
    [key addItemsWithTitles:keys()];
    alert.accessoryView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 30)];
    [alert.accessoryView addSubview:mods];
    [alert.accessoryView addSubview:key];
    [alert addButtonWithTitle:@"Save"];
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Reset"];
    BOOL saved = NO;
    while (!saved) {
        NSRange plus = [selection rangeOfString:@"+" options:NSBackwardsSearch];
        [mods selectItemWithTitle:[selection substringToIndex:plus.location]];
        [key selectItemWithTitle:[selection substringFromIndex:NSMaxRange(plus)]];
        NSModalResponse result = [alert runModal];
        if (result == NSAlertThirdButtonReturn) {
            selection = defaultShortcut;
            alert.informativeText = @"Choose Save to use the default shortcut.";
            continue;
        }
        if (result != NSAlertFirstButtonReturn) break;
        selection = [NSString stringWithFormat:@"%@+%@", mods.titleOfSelectedItem, key.titleOfSelectedItem];
        NSError *error = nil;
        saved = [self apply:selection save:YES error:&error];
        if (!saved) alert.informativeText = error.localizedDescription;
    }
    _editing = NO;
    return saved;
}
@end
