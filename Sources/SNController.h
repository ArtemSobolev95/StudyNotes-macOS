//
//  SNController.h — opens the note of a study in the Notes app, and keeps account of which studies have one.
//

#import <Cocoa/Cocoa.h>

@class SNStudy;

@interface SNController : NSObject
+ (SNController *)shared;
/// The icon of the Notes app, white or as the Dock shows it (see the settings).
+ (NSImage *)icon;
- (void)openNoteOf:(SNStudy *)study;
- (void)addNoteToReportOf:(SNStudy *)study;
- (void)showSettings;
@end
