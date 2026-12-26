//
//  SNColumn.m
//
//  The viewer asks every row for the value of a column by the column's identifier. "type" is a value that
//  every row has (studies, series, results of a node), and no column of the viewer uses it, so the list
//  gives no error; the cell ignores the value and draws the icon. The viewer's own "Note" column is
//  another thing, a text kept in its database, and is not touched.
//

#import "SNColumn.h"
#import <CoreData/CoreData.h>

static NSString *const SNColumnIdentifier = @"type";

/// The study of a row of the list; nil for a series, or for a study that is not in the database.
static id SNStudyAt(NSOutlineView *outline, NSInteger row)
{
    if (row < 0 || row >= outline.numberOfRows) return nil;
    id item = [outline itemAtRow:row];
    if (![item isKindOfClass:NSManagedObject.class]) return nil;
    return [[[item entity] name] isEqualToString:@"Study"] ? item : nil;
}

static NSRect SNIconRect(NSRect cell)
{
    // The size and the place of the icon in the viewer's Report column (ImageAndTextCell).
    return NSMakeRect(cell.origin.x + 3, cell.origin.y + ceil((cell.size.height - 16) / 2), 16, 16);
}

// Not in the cell: AppKit copies cells bit by bit, which ARC does not count.
static NSImage *SNNoteIcon;
static BOOL (^SNHasNote)(NSString *);

@interface SNIconCell : NSTextFieldCell
@end

@implementation SNIconCell

/// No tip with the value of the cell, which is not shown.
- (NSRect)expansionFrameWithFrame:(NSRect)frame inView:(NSView *)view { return NSZeroRect; }

- (void)drawWithFrame:(NSRect)frame inView:(NSView *)view
{
    if (![view isKindOfClass:NSOutlineView.class]) return;
    NSOutlineView *outline = (NSOutlineView *)view;
    id study = SNStudyAt(outline, [outline rowAtPoint:NSMakePoint(NSMidX(frame), NSMidY(frame))]);
    NSString *uid = [study valueForKey:@"studyInstanceUID"];
    if (![uid isKindOfClass:NSString.class] || uid.length == 0 || !SNHasNote(uid)) return;
    [SNNoteIcon drawInRect:SNIconRect(frame) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
                     fraction:1.0 respectFlipped:YES hints:nil];
}

@end

@implementation SNColumn {
    __weak NSOutlineView *_outline;
    id _monitor;
}

+ (SNColumn *)addTo:(NSOutlineView *)outline
            hasNote:(BOOL (^)(NSString *))hasNote open:(void (^)(id))open
{
    if (outline == nil || [outline tableColumnWithIdentifier:SNColumnIdentifier]) return nil;

    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:SNColumnIdentifier];
    column.headerCell.stringValue = @"Notes";
    NSFont *headerFont = [outline.tableColumns.firstObject headerCell].font;
    if (headerFont) column.headerCell.font = headerFont;
    column.minWidth = 26;
    column.maxWidth = 90;
    column.width = 44;
    column.resizingMask = NSTableColumnUserResizingMask;
    column.editable = NO;
    SNIconCell *cell = [[SNIconCell alloc] initTextCell:@""];
    SNHasNote = [hasNote copy];
    cell.editable = NO;
    cell.selectable = NO;
    column.dataCell = cell;

    // Where the viewer last saved it, or after the patient's name the first time. Hidden only if it was
    // hidden with the header's menu, whose states the viewer keeps in COLUMNSDATABASE.
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *before = @"name";
    id state = [defaults dictionaryForKey:@"COLUMNSDATABASE"][SNColumnIdentifier];
    NSString *previous = nil;
    for (NSDictionary *entry in [defaults arrayForKey:@"databaseColumns2"]) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSString *identifier = entry[@"Identifier"];
        if ([identifier isEqual:SNColumnIdentifier]) {
            if (previous) before = previous;
            CGFloat width = [entry[@"Width"] doubleValue];
            if (width >= column.minWidth && width <= column.maxWidth) column.width = width;
        }
        if ([identifier isKindOfClass:NSString.class]) previous = identifier;
    }

    // The list takes the width of a new column from the others: give it back to them.
    NSMutableDictionary *widths = [NSMutableDictionary dictionary];
    for (NSTableColumn *other in outline.tableColumns) widths[other.identifier] = @(other.width);
    column.hidden = [state respondsToSelector:@selector(boolValue)] && ![state boolValue];
    [outline addTableColumn:column];
    NSInteger from = [outline columnWithIdentifier:SNColumnIdentifier], after = [outline columnWithIdentifier:before];
    if (from > 0 && after >= 0 && after + 1 < from) [outline moveColumn:from toColumn:after + 1];
    for (NSTableColumn *other in outline.tableColumns) {
        NSNumber *width = widths[other.identifier];
        if (width && other.width != width.doubleValue) other.width = width.doubleValue;
    }

    SNColumn *result = [[SNColumn alloc] init];
    result->_outline = outline;
    // The click is taken before the list sees it, so it neither opens the study nor starts an edit or a drag.
    __weak NSOutlineView *weakOutline = outline;
    result->_monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *event) {
        NSOutlineView *list = weakOutline;
        if (list == nil || event.window == nil || event.window != list.window || list.isHiddenOrHasHiddenAncestor) return event;
        if (event.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagControl | NSEventModifierFlagOption)) return event;
        if (list.window.attachedSheet) return event;
        NSPoint point = [list convertPoint:event.locationInWindow fromView:nil];
        if (!NSPointInRect(point, list.visibleRect)) return event;
        NSInteger clicked = [list columnAtPoint:point], row = [list rowAtPoint:point];
        if (clicked < 0 || ![[list.tableColumns[clicked] identifier] isEqualToString:SNColumnIdentifier]) return event;
        id study = SNStudyAt(list, row);
        NSString *uid = [study valueForKey:@"studyInstanceUID"];
        if (![uid isKindOfClass:NSString.class] || !SNHasNote(uid)) return event;
        if (!NSPointInRect(point, NSInsetRect(SNIconRect([list frameOfCellAtColumn:clicked row:row]), -4, -2))) return event;
        [list selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        if (event.clickCount == 1) open(study);
        return nil;
    }];
    return result;
}

- (NSImage *)icon { return SNNoteIcon; }

- (void)setIcon:(NSImage *)icon
{
    SNNoteIcon = icon;
    [self redraw];
}

- (void)redraw
{
    NSOutlineView *outline = _outline;
    NSInteger column = [outline columnWithIdentifier:SNColumnIdentifier];
    if (outline && column >= 0) [outline setNeedsDisplayInRect:[outline rectOfColumn:column]];
}

@end
