//
//  SNNotesWindow.h — the windows of the Notes app: keeps a note's window on top, closes those of other
//  studies. Uses the Accessibility interface of macOS, which the person must allow for the viewer.
//

#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, SNPin) { SNPinDone, SNPinNotAllowed, SNPinNoWindow, SNPinFailed };

@interface SNNotesWindow : NSObject
/// Whether macOS lets the viewer do this. ask: shows the system's request when it does not. Main thread.
+ (BOOL)allowed:(BOOL)ask;
/// Closes the windows that hold a note of another study: a title with a code other than `code`. Notes saves by
/// itself. Other windows of Notes are left alone.
+ (void)closeStudyNotesExcept:(NSString *)code;
/// Closes the window that holds this study's note.
+ (void)closeStudyNote:(NSString *)code;
/// Waits for the window of the note (`code` in its title, or the title `name`), and chooses Window ›
/// Keep on Top for it. atEnd: also puts the insertion point after the text. On a background queue.
+ (SNPin)pinNoteWithCode:(NSString *)code name:(NSString *)name keepOnTop:(BOOL)keepOnTop atEnd:(BOOL)atEnd;
@end
