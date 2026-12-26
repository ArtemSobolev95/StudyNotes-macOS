//
//  SNDeletion.m
//
//  The viewer has no notification for a deleted study, so the saves of its database are watched. A study
//  counts as deleted by the person when, all at once:
//    - the save is on the main thread, while the viewer shows its progress panel ("Deleting…"), which it
//      does for the Delete command: an automatic cleanup shows none;
//    - every series of the study goes with it: a merge moves them to the other study;
//    - the save succeeds, and two seconds later no local database has the study (an edit of the DICOM
//      fields takes a study out and puts it in again).
//

#import "SNDeletion.h"
#import <Cocoa/Cocoa.h>
#import <CoreData/CoreData.h>
#import <OsiriXAPI/DicomDatabase.h>

@implementation SNDeletion {
    void (^_deleted)(NSArray<NSString *> *);
    __weak NSManagedObjectContext *_saving;
    NSSet<NSString *> *_going;
}

+ (SNDeletion *)watch:(void (^)(NSArray<NSString *> *))deleted
{
    SNDeletion *watcher = [[SNDeletion alloc] init];
    watcher->_deleted = [deleted copy];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:watcher selector:@selector(willSave:) name:NSManagedObjectContextWillSaveNotification object:nil];
    [center addObserver:watcher selector:@selector(didSave:) name:NSManagedObjectContextDidSaveNotification object:nil];
    return watcher;
}

static BOOL SNProgressPanelIsShown(void)
{
    Class panel = NSClassFromString(@"WaitRendering");
    if (panel == Nil) return NO;
    for (NSWindow *window in NSApp.windows) {
        if (window.isVisible && [window.windowController isKindOfClass:panel]) return YES;
    }
    return NO;
}

- (void)willSave:(NSNotification *)notification
{
    // Other threads save too: nothing of this object is touched there.
    if (!NSThread.isMainThread) return;
    _going = nil;
    _saving = nil;
    NSManagedObjectContext *context = notification.object;
    if (context.deletedObjects.count == 0 || !SNProgressPanelIsShown()) return;
    @try {
        NSMutableSet *going = [NSMutableSet set];
        for (NSManagedObject *object in context.deletedObjects) {
            if (![object.entity.name isEqualToString:@"Study"]) continue;
            NSDictionary *stored = [object committedValuesForKeys:@[@"studyInstanceUID", @"series"]];
            NSString *uid = stored[@"studyInstanceUID"];
            if (![uid isKindOfClass:NSString.class] || uid.length == 0) continue;
            BOOL whole = YES;
            id series = stored[@"series"];
            if ([series isKindOfClass:NSSet.class]) {
                for (NSManagedObject *one in series) if (!one.isDeleted) { whole = NO; break; }
            }
            if (whole) [going addObject:uid];
        }
        if (going.count == 0) return;
        _going = going;
        _saving = context;
    } @catch (NSException *exception) {
        NSLog(@"StudyNotes: deletion not followed: %@", exception);
    }
}

- (void)didSave:(NSNotification *)notification
{
    if (!NSThread.isMainThread || _going == nil || notification.object != _saving) return;
    NSSet *gone = _going;
    _going = nil;
    _saving = nil;
    [self performSelector:@selector(settle:) withObject:gone afterDelay:2.0];
}

/// Whether a local database still has the study. In doubt, yes: the note stays.
static BOOL SNStudyIsKept(NSString *uid)
{
    __block BOOL kept = NO;
    for (DicomDatabase *database in [DicomDatabase allDatabases]) {
        if (![database isLocal]) continue;
        NSManagedObjectContext *context = database.managedObjectContext;
        if (context == nil) continue;
        void (^look)(void) = ^{
            NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName:@"Study"];
            request.predicate = [NSPredicate predicateWithFormat:@"studyInstanceUID == %@", uid];
            NSUInteger count = [context countForFetchRequest:request error:NULL];
            if (count > 0) kept = YES;      // NSNotFound, an error, too
        };
        if (context.concurrencyType == NSMainQueueConcurrencyType || context.concurrencyType == NSPrivateQueueConcurrencyType) {
            [context performBlockAndWait:look];
        } else {
            look();
        }
        if (kept) return YES;
    }
    return NO;
}

- (void)settle:(NSSet<NSString *> *)gone
{
    NSMutableArray *uids = [NSMutableArray array];
    @try {
        for (NSString *uid in gone) if (!SNStudyIsKept(uid)) [uids addObject:uid];
    } @catch (NSException *exception) {
        NSLog(@"StudyNotes: notes of deleted studies kept: %@", exception);
        return;
    }
    if (uids.count) _deleted(uids);
}

@end
