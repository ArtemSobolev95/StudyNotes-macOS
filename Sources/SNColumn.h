//
//  SNColumn.h — the "Notes" column of the study list (IsiX): an icon in the row of each study that has a note.
//

#import <Cocoa/Cocoa.h>

@interface SNColumn : NSObject
/// hasNote: asked for each study drawn, with its Study Instance UID. open: a click on the icon.
+ (SNColumn *)addTo:(NSOutlineView *)outline
            hasNote:(BOOL (^)(NSString *studyUID))hasNote open:(void (^)(id study))open;
@property (nonatomic, strong) NSImage *icon;
- (void)redraw;
@end
