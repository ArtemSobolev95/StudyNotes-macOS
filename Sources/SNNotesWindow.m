//
//  SNNotesWindow.m
//

#import "SNNotesWindow.h"
#import "SNText.h"
#import <ApplicationServices/ApplicationServices.h>

@implementation SNNotesWindow

+ (BOOL)allowed:(BOOL)ask
{
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @(ask)});
}

#pragma mark - Accessibility

static id SNGet(id element, CFStringRef attribute)
{
    if (element == nil) return nil;
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue((__bridge AXUIElementRef)element, attribute, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static NSArray *SNList(id element, CFStringRef attribute)
{
    id value = SNGet(element, attribute);
    return [value isKindOfClass:NSArray.class] ? value : @[];
}

static NSString *SNTextOf(id element, CFStringRef attribute)
{
    id value = SNGet(element, attribute);
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static pid_t SNNotesPID(void)
{
    return [[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.Notes"] firstObject].processIdentifier;
}

static id SNNotesElement(void)
{
    pid_t pid = SNNotesPID();
    if (pid <= 0) return nil;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(app, 2.0);
    return CFBridgingRelease(app);
}

static BOOL SNFrameOf(id window, CGRect *frame)
{
    id position = SNGet(window, kAXPositionAttribute), size = SNGet(window, kAXSizeAttribute);
    if (position == nil || size == nil) return NO;
    return AXValueGetValue((__bridge AXValueRef)position, kAXValueTypeCGPoint, &frame->origin)
        && AXValueGetValue((__bridge AXValueRef)size, kAXValueTypeCGSize, &frame->size);
}

/// Whether the window really floats, asked of the window server: the check mark of a menu that has not been
/// opened can be out of date, and choosing the command again would turn it off.
static BOOL SNFloats(id window)
{
    CGRect frame;
    if (!SNFrameOf(window, &frame)) return NO;
    pid_t pid = SNNotesPID();
    NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionAll, kCGNullWindowID));
    for (NSDictionary *info in all) {
        if ([info[(__bridge NSString *)kCGWindowOwnerPID] intValue] != pid) continue;
        if ([info[(__bridge NSString *)kCGWindowLayer] integerValue] <= 0) continue;
        CGRect bounds;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)info[(__bridge NSString *)kCGWindowBounds], &bounds)) continue;
        if (fabs(bounds.origin.x - frame.origin.x) < 2 && fabs(bounds.origin.y - frame.origin.y) < 2
            && fabs(bounds.size.width - frame.size.width) < 2 && fabs(bounds.size.height - frame.size.height) < 2) return YES;
    }
    return NO;
}

static id SNKeepOnTopItem(id app)
{
    NSArray *titles = @[@"Keep on Top", @"Float on Top", @"Держать поверх", @"Поверх остальных", @"Поверх других окон", @"Поверх остальных окон"];
    for (id barItem in SNList(SNGet(app, kAXMenuBarAttribute), kAXChildrenAttribute)) {
        for (id menu in SNList(barItem, kAXChildrenAttribute)) {
            for (id item in SNList(menu, kAXChildrenAttribute)) {
                if ([titles containsObject:SNTextOf(item, kAXTitleAttribute)]) return item;
                // In another language: by the name of the command, where macOS gives it.
                NSString *command = [SNTextOf(item, kAXIdentifierAttribute) lowercaseString];
                if ([command containsString:@"keepontop"] || [command containsString:@"floatontop"]) return item;
            }
        }
    }
    return nil;
}

#pragma mark - Commands

static void SNCloseWindows(BOOL (^chosen)(NSSet<NSString *> *codes))
{
    if (!AXIsProcessTrusted()) return;
    for (id window in SNList(SNNotesElement(), kAXWindowsAttribute)) {
        NSSet *codes = SNCodesIn(@[SNTextOf(window, kAXTitleAttribute)]);
        if (codes.count == 0 || !chosen(codes)) continue;
        id button = SNGet(window, kAXCloseButtonAttribute);
        if (button) AXUIElementPerformAction((__bridge AXUIElementRef)button, kAXPressAction);
    }
}

+ (void)closeStudyNotesExcept:(NSString *)code
{
    SNCloseWindows(^BOOL(NSSet *codes) { return ![codes containsObject:code]; });
}

+ (void)closeStudyNote:(NSString *)code
{
    SNCloseWindows(^BOOL(NSSet *codes) { return [codes containsObject:code]; });
}

+ (SNPin)pinNoteWithCode:(NSString *)code name:(NSString *)name keepOnTop:(BOOL)keepOnTop atEnd:(BOOL)atEnd
{
    if (!AXIsProcessTrusted()) return SNPinNotAllowed;

    // The command acts on the main window of Notes: only when that is this note's.
    id app = nil, window = nil;
    for (int i = 0; i < 40 && window == nil; i++) {
        app = SNNotesElement();
        for (id candidate in SNList(app, kAXWindowsAttribute)) {
            NSString *title = SNTextOf(candidate, kAXTitleAttribute);
            if (![title containsString:code] && !(name.length && [title isEqualToString:name])) continue;
            AXUIElementPerformAction((__bridge AXUIElementRef)candidate, kAXRaiseAction);
            AXUIElementSetAttributeValue((__bridge AXUIElementRef)candidate, kAXMainAttribute, kCFBooleanTrue);
            id main = SNGet(app, kAXMainWindowAttribute);
            if (main && CFEqual((__bridge CFTypeRef)main, (__bridge CFTypeRef)candidate)) window = candidate;
        }
        if (window == nil) [NSThread sleepForTimeInterval:0.1];
    }
    if (window == nil) return SNPinNoWindow;

    if (atEnd) {
        id text = SNGet(app, kAXFocusedUIElementAttribute);
        NSNumber *length = SNGet(text, kAXNumberOfCharactersAttribute);
        if ([SNTextOf(text, kAXRoleAttribute) isEqualToString:(__bridge NSString *)kAXTextAreaRole] && [length isKindOfClass:NSNumber.class]) {
            CFRange range = CFRangeMake(length.integerValue, 0);
            id end = CFBridgingRelease(AXValueCreate(kAXValueTypeCFRange, &range));
            AXUIElementSetAttributeValue((__bridge AXUIElementRef)text, kAXSelectedTextRangeAttribute, (__bridge CFTypeRef)end);
        }
    }
    if (!keepOnTop) return SNPinDone;

    for (int attempt = 0; attempt < 3; attempt++) {
        if (SNFloats(window)) return SNPinDone;
        id item = SNKeepOnTopItem(app);
        if (item) AXUIElementPerformAction((__bridge AXUIElementRef)item, kAXPressAction);
        // Never chosen twice before the window has had time to change: the second would undo the first.
        for (int i = 0; i < 10; i++) {
            [NSThread sleepForTimeInterval:0.1];
            if (SNFloats(window)) return SNPinDone;
        }
    }
    return SNPinFailed;
}

@end
