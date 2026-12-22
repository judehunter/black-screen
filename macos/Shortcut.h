#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>

static const OSType BlackScreenSignature = 'BlSc';

@interface Shortcut : NSObject
@property(readonly, copy) NSString *current;
@property(readonly) UInt32 identifier;
@property(readonly) BOOL editing;
- (instancetype)initWithDirectory:(NSURL *)directory;
- (BOOL)load:(NSError **)error;
- (BOOL)apply:(NSString *)name save:(BOOL)save error:(NSError **)error;
- (BOOL)choose;
- (void)invalidate;
@end
