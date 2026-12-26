//
//  SNFilter.m — the menu command and the toolbar item, in the 2D viewer and in the Database window.
//

#import "SNFilter.h"
#import "SNController.h"
#import "SNStudy.h"

/// The menu titles in Info.plist; the viewer finds the plugin by the first, also from the toolbar.
static NSString *const SNMenuTitle = @"Study Notes";
static NSString *const SNReportTitle = @"Add Note to Report";
static NSString *const SNSettingsTitle = @"Study Notes Settings…";

@implementation SNFilter

- (void)initPlugin
{
    [SNController shared];
}

- (long)filterImage:(NSString *)menuName
{
    if ([menuName isEqualToString:SNSettingsTitle]) {
        [[SNController shared] showSettings];
        return 0;
    }
    SNStudy *study = viewerController ? [SNStudy studyOfViewer:viewerController] : [SNStudy selectedStudy];
    if (study == nil) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"No study";
        alert.informativeText = @"Open a study, or select one in the Database window, then click Study Notes again.";
        [alert addButtonWithTitle:@"OK"];
        [alert runModal];
        return 0;
    }
    if ([menuName isEqualToString:SNReportTitle]) [[SNController shared] addNoteToReportOf:study];
    else [[SNController shared] openNoteOf:study];
    return 0;
}

#pragma mark - Toolbar

static NSToolbarItem *SNToolbarItem(NSString *identifier, id controller)
{
    if (![identifier isEqualToString:SNMenuTitle]) return nil;
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:identifier];
    item.label = SNMenuTitle;          // the viewer runs the plugin named by the label
    item.paletteLabel = SNMenuTitle;
    item.toolTip = @"Open the note of this study in Notes";
    item.image = [SNController icon];
    item.target = controller;
    item.action = @selector(executeFilterFromToolbar:);
    return item;
}

- (NSToolbarItem *)toolbarItemForItemIdentifier:(NSString *)identifier forViewer:(id)controller
{
    return SNToolbarItem(identifier, controller);
}

- (NSToolbarItem *)toolbarItemForItemIdentifier:(NSString *)identifier forBrowserController:(id)controller
{
    return SNToolbarItem(identifier, controller);
}

// The 2D viewer offers the item by itself (Info.plist: pluginType "other", allowToolbarIcon).
- (NSArray *)toolbarAllowedIdentifiersForBrowserController:(id)controller
{
    return @[SNMenuTitle];
}

@end
