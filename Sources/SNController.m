//
//  SNController.m
//
//  Notes is asked on one background queue, in order. What the icons of the study list show is kept in a
//  private file, and brought up to date after a note is opened and whenever the viewer comes to the front
//  while Notes is running: Notes is never started for that.
//

#import "SNController.h"
#import "SNColumn.h"
#import "SNDeletion.h"
#import "SNNotesApp.h"
#import "SNNotesWindow.h"
#import "SNStudy.h"
#import "SNText.h"
#import <OsiriXAPI/BrowserController.h>

static NSString *const SNFolderName = @"IsiX";
static NSString *const SNToolbarItem = @"Study Notes";
static NSString *const SNOnTopKey = @"StudyNotesKeepOnTop";
static NSString *const SNOneKey = @"StudyNotesOneAtATime";
static NSString *const SNAccountKey = @"StudyNotesAccount";
static NSString *const SNPatientKey = @"StudyNotesPatientInTitle";
static NSString *const SNDockIconKey = @"StudyNotesDockIcon";
static NSString *const SNOnDeleteKey = @"StudyNotesOnDelete";
static NSString *const SNOldDeleteKey = @"StudyNotesDeleteWithStudy";   // 2.1: yes or no

/// What becomes of the note of a study that the person deletes. The numbers are saved.
typedef NS_ENUM(NSInteger, SNOnDelete) { SNOnDeleteAsk = 0, SNOnDeleteKeep = 1, SNOnDeleteDelete = 2 };
static NSString *const SNSetUpKey = @"StudyNotesSetUp";
static NSString *const SNToolbarKey = @"StudyNotesInDatabaseToolbar";
static NSString *const SNFolderEntry = @"*";   // in the store, beside the study UIDs

@implementation SNController {
    NSOperationQueue *_queue;
    NSMutableDictionary<NSString *, NSDictionary *> *_store;   // study UID → {id, elsewhere}; "*" → {ids, codes}
    NSSet<NSString *> *_ids, *_codes;                          // the notes in the folder
    NSMutableDictionary<NSString *, NSString *> *_codeOf;      // study UID → code
    NSMutableSet<NSString *> *_opening;
    SNColumn *_column;
    SNDeletion *_deletion;
    BOOL _askedForAccess, _toldAboutTop, _listing;
    int _tries;
}

+ (SNController *)shared
{
    static SNController *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[SNController alloc] init]; });
    return shared;
}

/// iconForFile: gives the icon in the style chosen in System Settings › Appearance (dark, clear, tinted).
/// The icon file in the application is always the classic one.
+ (NSImage *)icon
{
    NSURL *notes = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.apple.Notes"];
    NSImage *icon = nil;
    if (notes && [NSUserDefaults.standardUserDefaults boolForKey:SNDockIconKey]) {
        icon = [[NSWorkspace.sharedWorkspace iconForFile:notes.path] copy];
    } else if (notes) {
        NSBundle *bundle = [NSBundle bundleWithURL:notes];
        NSString *name = [bundle.infoDictionary[@"CFBundleIconFile"] stringByDeletingPathExtension];
        NSString *path = [bundle pathForResource:name.length ? name : @"AppIcon" ofType:@"icns"];
        icon = path ? [[NSImage alloc] initWithContentsOfFile:path] : nil;
    }
    if (icon == nil) {      // the plugin's own, white too
        NSString *path = [[NSBundle bundleForClass:SNController.class] pathForResource:@"StudyNotes-icon" ofType:@"png"];
        icon = path ? [[NSImage alloc] initWithContentsOfFile:path] : nil;
    }
    icon.size = NSMakeSize(32, 32);
    return icon;
}

/// Puts the icon in again where it is shown.
- (void)refreshIcons
{
    NSImage *icon = [SNController icon];
    _column.icon = icon;
    for (NSWindow *window in NSApp.windows) {
        for (NSToolbarItem *item in window.toolbar.items) {
            if ([item.itemIdentifier isEqualToString:SNToolbarItem]) item.image = icon;
        }
    }
}

- (instancetype)init
{
    if ((self = [super init])) {
        [NSUserDefaults.standardUserDefaults registerDefaults:@{SNOnTopKey: @YES, SNOneKey: @YES, SNPatientKey: @NO, SNDockIconKey: @NO}];
        // 2.1 deleted notes unless told not to. A "no" stays; its "yes" was not a choice, so now it asks.
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        if ([defaults objectForKey:SNOldDeleteKey]) {
            if (![defaults boolForKey:SNOldDeleteKey]) [defaults setInteger:SNOnDeleteKeep forKey:SNOnDeleteKey];
            [defaults removeObjectForKey:SNOldDeleteKey];
        }
        _queue = [[NSOperationQueue alloc] init];
        _queue.maxConcurrentOperationCount = 1;
        _codeOf = [NSMutableDictionary dictionary];
        _opening = [NSMutableSet set];
        _store = [[NSDictionary dictionaryWithContentsOfFile:[self storePath]] mutableCopy] ?: [NSMutableDictionary dictionary];
        _ids = [NSSet setWithArray:_store[SNFolderEntry][@"ids"] ?: @[]];
        _codes = [NSSet setWithArray:_store[SNFolderEntry][@"codes"] ?: @[]];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(becameActive:)
                                                   name:NSApplicationDidBecomeActiveNotification object:nil];
        // Plugins load before the Database window is made.
        [self performSelector:@selector(equipDatabaseWindow) withObject:nil afterDelay:1.0];
    }
    return self;
}

#pragma mark - Database window

- (void)equipDatabaseWindow
{
    BrowserController *browser = [BrowserController currentBrowser];
    NSToolbar *toolbar = browser.window.toolbar;
    if (toolbar == nil || browser.databaseOutline == nil || !browser.window.isVisible) {
        if (++_tries < 300) [self performSelector:@selector(equipDatabaseWindow) withObject:nil afterDelay:1.0];
        return;
    }

    // Once: an item the person takes out of the toolbar stays out.
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![defaults boolForKey:SNToolbarKey]) {
        NSUInteger place = toolbar.items.count;
        BOOL there = NO;
        for (NSUInteger i = 0; i < toolbar.items.count; i++) {
            NSString *identifier = toolbar.items[i].itemIdentifier;
            if ([identifier isEqualToString:SNToolbarItem]) there = YES;
            if ([identifier isEqualToString:@"Report.icns"]) place = i + 1;
        }
        @try {
            if (!there) [toolbar insertItemWithItemIdentifier:SNToolbarItem atIndex:place];
            [defaults setBool:YES forKey:SNToolbarKey];
        } @catch (NSException *exception) {
            NSLog(@"StudyNotes: toolbar item not added: %@", exception);
        }
    }

    // From here on: what the viewer does with its database while it starts is not the person's doing.
    __weak SNController *weakController = self;
    _deletion = [SNDeletion watch:^(NSArray<NSString *> *uids) { [weakController studiesDeleted:uids]; }];

#ifdef SN_ISIX
    @try {
        __weak SNController *weakSelf = self;
        _column = [SNColumn addTo:(NSOutlineView *)browser.databaseOutline
                          hasNote:^BOOL(NSString *uid) { return [weakSelf hasNote:uid]; }
                             open:^(id study) { [weakSelf openNoteOf:[SNStudy studyOfObject:study]]; }];
        _column.icon = [SNController icon];
        // The header's menu, that shows and hides columns, is made again with the new one.
        if (_column && [browser respondsToSelector:@selector(buildColumnsMenu)]) {
            [browser performSelector:@selector(buildColumnsMenu) withObject:nil afterDelay:0];
        }
    } @catch (NSException *exception) {
        NSLog(@"StudyNotes: column not added: %@", exception);
    }
#endif
}

#pragma mark - Which studies have a note

- (NSString *)storePath
{
    NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    return [support stringByAppendingPathComponent:@"StudyNotes/notes.plist"];
}

- (void)writeStore
{
    NSString *path = [self storePath];
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                      attributes:@{NSFilePosixPermissions: @0700} error:NULL];
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:_store format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    if (![data writeToFile:path atomically:YES]) NSLog(@"StudyNotes: cannot write %@", path);
    [files setAttributes:@{NSFilePosixPermissions: @0600} ofItemAtPath:path error:NULL];
}

/// Called for each row that the study list draws: only looks in memory.
- (BOOL)hasNote:(NSString *)uid
{
    NSDictionary *entry = _store[uid];
    if ([entry[@"elsewhere"] boolValue]) return YES;
    if (entry[@"id"] && [_ids containsObject:entry[@"id"]]) return YES;
    NSString *code = _codeOf[uid];
    if (code == nil) _codeOf[uid] = code = SNStudyCode(uid);
    return [_codes containsObject:code];
}

/// The person may have moved the note to a folder of their own: then the folder's list does not tell.
- (void)remember:(SNFound *)note of:(NSString *)uid
{
    if (note) {
        BOOL elsewhere = note.folder.length && ![note.folder isEqualToString:SNFolderName];
        _store[uid] = elsewhere ? @{@"id": note.noteID, @"elsewhere": @YES} : @{@"id": note.noteID};
        _ids = [_ids setByAddingObject:note.noteID];
    } else {
        NSString *noteID = _store[uid][@"id"];
        if (noteID) _ids = [_ids objectsPassingTest:^BOOL(NSString *one, BOOL *stop) { return ![one isEqualToString:noteID]; }];
        [_store removeObjectForKey:uid];
        _codes = [_codes objectsPassingTest:^BOOL(NSString *code, BOOL *stop) { return ![code isEqualToString:SNStudyCode(uid)]; }];
    }
    [self writeStore];
    [_column redraw];
}

- (void)becameActive:(NSNotification *)notification
{
    // The style of the icons may have been changed in System Settings meanwhile.
    if ([NSUserDefaults.standardUserDefaults boolForKey:SNDockIconKey]) [self refreshIcons];
    if (![NSUserDefaults.standardUserDefaults boolForKey:SNSetUpKey]) return;
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.Notes"].count == 0) return;
    [self listNotes];
}

- (void)listNotes
{
    if (_listing) return;
    _listing = YES;
    [_queue addOperationWithBlock:^{
        NSArray *ids = nil, *names = nil;
        BOOL listed = [SNNotesApp listFolder:SNFolderName ids:&ids names:&names error:NULL];
        NSSet *codes = listed ? SNCodesIn(names) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_listing = NO;
            if (!listed) return;
            NSSet *all = [NSSet setWithArray:ids];
            self->_ids = all;
            self->_codes = codes;
            NSDictionary *kept = self->_store[SNFolderEntry];
            if (kept && [all isEqualToSet:[NSSet setWithArray:kept[@"ids"]]] && [codes isEqualToSet:[NSSet setWithArray:kept[@"codes"]]]) {
                [self->_column redraw];
                return;
            }
            self->_store[SNFolderEntry] = @{@"ids": all.allObjects, @"codes": codes.allObjects};
            [self writeStore];
            [self->_column redraw];
        });
    }];
}

#pragma mark - Opening

- (SNPlace *)placeOf:(SNStudy *)study
{
    SNPlace *place = [[SNPlace alloc] init];
    place.noteID = _store[study.uid][@"id"];
    place.account = [NSUserDefaults.standardUserDefaults stringForKey:SNAccountKey];
    place.folder = SNFolderName;
    place.code = study.code;
    return place;
}

- (NSString *)titleOf:(SNStudy *)study
{
    NSString *patient = nil;
    if ([NSUserDefaults.standardUserDefaults boolForKey:SNPatientKey]) {
        NSMutableArray *parts = [NSMutableArray array];
        if (study.patientName.length) [parts addObject:study.patientName];
        if (study.patientID.length) [parts addObject:study.patientID];
        patient = [parts componentsJoinedByString:@", "];
    }
    return SNTitle(patient, study.modality, study.studyDescription, study.dateText, study.code);
}

- (void)openNoteOf:(SNStudy *)study
{
    if (study == nil) { NSBeep(); return; }
    if (![NSUserDefaults.standardUserDefaults boolForKey:SNSetUpKey]) {
        [self showSettingsThen:^{ [self openNoteOf:study]; }];
        return;
    }
    if ([_opening containsObject:study.uid]) return;
    [_opening addObject:study.uid];
    [self offerDraftOf:study];

    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL onTop = [defaults boolForKey:SNOnTopKey], one = [defaults boolForKey:SNOneKey];
    SNPlace *place = [self placeOf:study];
    NSString *html = SNHTML([self titleOf:study]);
    [_queue addOperationWithBlock:^{
        NSError *error = nil;
        SNFound *note = [SNNotesApp noteAt:place error:&error];
        BOOL made = note == nil && error == nil;
        if (made) note = [SNNotesApp makeHTML:html at:place error:&error];
        SNPin pin = SNPinDone;
        if (note && [SNNotesApp showNoteID:note.noteID error:&error]) {
            if (one) [SNNotesWindow closeStudyNotesExcept:place.code];
            pin = [SNNotesWindow pinNoteWithCode:place.code name:note.name keepOnTop:onTop atEnd:made];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_opening removeObject:study.uid];
            if (note) {
                [self remember:note of:study.uid];
                [self listNotes];
            }
            // From the run loop: an alert run inside a block of the main queue would hold up the viewer's blocks.
            if (error) [self performSelector:@selector(tellError:) withObject:error afterDelay:0];
            else if (onTop && pin != SNPinDone) [self performSelector:@selector(tellPin:) withObject:@(pin) afterDelay:0];
        });
    }];
}

/// Version 1 kept a text that had not reached Notes yet.
- (void)offerDraftOf:(SNStudy *)study
{
    NSString *draft = _store[study.uid][@"draft"];
    if (draft.length == 0) return;
    [self copyText:draft];
    [self tell:@"Unsaved text from the old note window" text:@"It is on the clipboard now: paste it into the note with ⌘V."];
}

- (void)copyText:(NSString *)text
{
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:text forType:NSPasteboardTypeString];
}

- (void)addNoteToReportOf:(SNStudy *)study
{
    if (study == nil) { NSBeep(); return; }
    SNPlace *place = [self placeOf:study];
    [_queue addOperationWithBlock:^{
        NSError *error = nil;
        SNFound *note = [SNNotesApp noteAt:place error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                [self performSelector:@selector(tellError:) withObject:error afterDelay:0];
                return;
            }
            [self remember:note of:study.uid];
            // U+FFFC stands for a picture or another attachment.
            NSString *text = [SNSplit(note.plaintext, study.code, NULL) stringByReplacingOccurrencesOfString:@"\uFFFC" withString:@""];
            if (SNNormalized(text).length == 0) {
                [self performSelector:@selector(tellEmpty) withObject:nil afterDelay:0];
                return;
            }
            [self copyText:SNNormalized(text)];
            // The report opens in its own application; the text waits on the clipboard.
            if (![study openReport]) [self performSelector:@selector(tellCopied) withObject:nil afterDelay:0];
        });
    }];
}

#pragma mark - Deleting

- (void)studiesDeleted:(NSArray<NSString *> *)uids
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    SNOnDelete choice = [defaults integerForKey:SNOnDeleteKey];
    if (![defaults boolForKey:SNSetUpKey] || choice == SNOnDeleteKeep) return;
    NSMutableArray<NSString *> *with = [NSMutableArray array];
    for (NSString *uid in uids) {
        if (_store[uid][@"id"] || [self hasNote:uid]) [with addObject:uid];
    }
    if (with.count == 0) return;         // Notes is not started for nothing
    // Many at once are asked about in any case.
    if ((choice != SNOnDeleteDelete || with.count > 10) && ![self askToDelete:with.count remember:choice != SNOnDeleteDelete]) return;

    NSMutableDictionary<NSString *, SNPlace *> *places = [NSMutableDictionary dictionary];
    for (NSString *uid in with) {
        SNPlace *place = [[SNPlace alloc] init];
        place.noteID = _store[uid][@"id"];
        place.folder = SNFolderName;
        place.code = SNStudyCode(uid);
        places[uid] = place;
    }
    [_queue addOperationWithBlock:^{
        NSMutableArray *done = [NSMutableArray array];
        NSError *problem = nil;
        for (NSString *uid in places) {
            SNPlace *place = places[uid];
            NSError *error = nil;
            // Not one that is in Recently Deleted: noteAt: leaves those out.
            SNFound *note = [SNNotesApp noteAt:place error:&error];
            if (note) {
                [SNNotesWindow closeStudyNote:place.code];
                [SNNotesApp deleteNoteID:note.noteID error:&error];
            }
            if (error) problem = error;
            else [done addObject:uid];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            for (NSString *uid in done) [self remember:nil of:uid];
            [self listNotes];
            if (problem) [self performSelector:@selector(tellNotDeleted:) withObject:problem afterDelay:0];
        });
    }];
}

/// YES to delete the notes. The studies are gone already; Return keeps the notes.
- (BOOL)askToDelete:(NSUInteger)count remember:(BOOL)remember
{
    BOOL one = count == 1;
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = one ? @"Keep the note of the deleted study?"
                            : [NSString stringWithFormat:@"Keep the %lu notes of the deleted studies?", (unsigned long)count];
    alert.informativeText = one
        ? @"Keep it if you have the study elsewhere, for example in a database on an external drive: the note opens from there too. A deleted note goes to Recently Deleted in Notes."
        : @"Keep them if you have the studies elsewhere, for example in a database on an external drive: the notes open from there too. Deleted notes go to Recently Deleted in Notes.";
    [alert addButtonWithTitle:one ? @"Keep Note" : @"Keep Notes"];
    [alert addButtonWithTitle:one ? @"Delete Note" : @"Delete Notes"];
    if (remember) {
        alert.showsSuppressionButton = YES;
        alert.suppressionButton.title = @"Always do this (change it in Study Notes Settings)";
    }
    BOOL delete = [alert runModal] == NSAlertSecondButtonReturn;
    if (remember && alert.suppressionButton.state == NSControlStateValueOn) {
        [NSUserDefaults.standardUserDefaults setInteger:delete ? SNOnDeleteDelete : SNOnDeleteKeep forKey:SNOnDeleteKey];
    }
    return delete;
}

- (void)tellNotDeleted:(NSError *)error
{
    if (error.code == SNErrorNotAllowed) { [self tellError:error]; return; }
    [self tell:@"A note could not be deleted" text:[NSString stringWithFormat:
        @"The study was deleted, but its note is still in Notes, in the folder “%@”.\n\n%@", SNFolderName, error.localizedDescription]];
}

#pragma mark - Messages

- (NSModalResponse)tell:(NSString *)title text:(NSString *)text button:(NSString *)button
{
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = text;
    if (button) [alert addButtonWithTitle:button];
    [alert addButtonWithTitle:button ? @"Not Now" : @"OK"];
    return [alert runModal];
}

- (void)tell:(NSString *)title text:(NSString *)text { [self tell:title text:text button:nil]; }
- (void)tellEmpty { [self tell:@"Nothing to add" text:@"This study has no note, or its note has no text (or is locked)."]; }
- (void)tellCopied { [self tell:@"Note copied" text:@"Bring the study to the front, open its report and paste with ⌘V."]; }

- (void)openPrivacy:(NSString *)pane
{
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
        [@"x-apple.systempreferences:com.apple.preference.security?" stringByAppendingString:pane]]];
}

- (void)tellError:(NSError *)error
{
    if (error.code == SNErrorNotAllowed) {
        if ([self tell:@"macOS does not allow control of Notes" text:@"Turn on Notes under this viewer in System Settings › Privacy & Security › Automation."
                button:@"Open Settings"] == NSAlertFirstButtonReturn) [self openPrivacy:@"Privacy_Automation"];
    } else if (error.code == SNErrorNoAccount) {
        [self tell:@"The Notes account is gone" text:@"Choose another one in Plugins › Others › StudyNotes › Study Notes Settings…"];
    } else {
        [self tell:@"Notes gave an error" text:error.localizedDescription];
    }
}

- (void)tellPin:(NSNumber *)pin
{
    if (pin.integerValue == SNPinNotAllowed) {
        if (_askedForAccess) return;     // once each time the viewer runs
        _askedForAccess = YES;
        if ([self tell:@"Allow the viewer to keep the note on top"
                  text:@"The note is open. To switch on Window › Keep on Top in Notes by itself, macOS needs your permission: turn on this viewer in System Settings › Privacy & Security › Accessibility, then click the Notes icon again."
                button:@"Open Settings"] == NSAlertFirstButtonReturn) {
            [SNNotesWindow allowed:YES];     // puts the viewer in the list
            [self openPrivacy:@"Privacy_Accessibility"];
        }
        return;
    }
    if (_toldAboutTop) return;
    _toldAboutTop = YES;
    [self tell:@"The note is open, but not kept on top" text:@"Choose Window › Keep on Top in Notes."];
}

#pragma mark - Settings

- (void)showSettings { [self showSettingsThen:nil]; }

- (void)showSettingsThen:(void (^)(void))done
{
    // Asking for the accounts is also what makes macOS ask for permission, the first time.
    [_queue addOperationWithBlock:^{
        NSError *error = nil;
        NSArray *accounts = [SNNotesApp accounts:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSMutableDictionary *info = [NSMutableDictionary dictionary];
            if (error) info[@"error"] = error;
            if (accounts) info[@"accounts"] = accounts;
            if (done) info[@"done"] = [done copy];
            [self performSelector:@selector(runSettings:) withObject:info afterDelay:0];
        });
    }];
}

- (NSButton *)check:(NSString *)title key:(NSString *)key at:(CGFloat)y in:(NSView *)view
{
    NSButton *box = [[NSButton alloc] initWithFrame:NSMakeRect(0, y, 400, 20)];
    [box setButtonType:NSButtonTypeSwitch];
    box.title = title;
    box.state = [NSUserDefaults.standardUserDefaults boolForKey:key] ? NSControlStateValueOn : NSControlStateValueOff;
    [view addSubview:box];
    return box;
}

- (void)runSettings:(NSDictionary *)info
{
    if (info[@"error"]) { [self tellError:info[@"error"]]; return; }
    NSArray<NSString *> *accounts = info[@"accounts"];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;

    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 172)];
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 146, 110, 18)];
    label.stringValue = @"New notes go to:";
    label.editable = NO;
    label.bordered = NO;
    label.drawsBackground = NO;
    [view addSubview:label];
    NSPopUpButton *account = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(112, 142, 288, 26) pullsDown:NO];
    [account addItemWithTitle:@"Default account of Notes"];
    for (NSString *name in accounts) {
        // By item, not by title: a pop-up button takes out an earlier item of the same title.
        [account.menu addItemWithTitle:name action:NULL keyEquivalent:@""].representedObject = name;
    }
    NSString *chosen = [defaults stringForKey:SNAccountKey];
    if (chosen && [accounts containsObject:chosen]) [account selectItemAtIndex:1 + (NSInteger)[accounts indexOfObject:chosen]];
    [view addSubview:account];
    NSButton *patient = [self check:@"Patient name and ID in the titles of new notes" key:SNPatientKey at:80 in:view];
    NSButton *onTop = [self check:@"Keep the note on top of all windows" key:SNOnTopKey at:56 in:view];
    NSButton *one = [self check:@"One study note at a time: close the previous one" key:SNOneKey at:32 in:view];
    NSTextField *deleteLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 6, 170, 18)];
    deleteLabel.stringValue = @"When a study is deleted:";
    deleteLabel.editable = NO;
    deleteLabel.bordered = NO;
    deleteLabel.drawsBackground = NO;
    [view addSubview:deleteLabel];
    NSPopUpButton *onDelete = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(172, 2, 228, 26) pullsDown:NO];
    [onDelete addItemWithTitle:@"Ask about its note"];      // in the order of SNOnDelete
    [onDelete addItemWithTitle:@"Keep its note"];
    [onDelete addItemWithTitle:@"Delete its note"];
    NSInteger current = [defaults integerForKey:SNOnDeleteKey];
    [onDelete selectItemAtIndex:current >= 0 && current <= 2 ? current : 0];
    [view addSubview:onDelete];
    NSTextField *iconLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 116, 110, 18)];
    iconLabel.stringValue = @"Icon:";
    iconLabel.editable = NO;
    iconLabel.bordered = NO;
    iconLabel.drawsBackground = NO;
    [view addSubview:iconLabel];
    NSPopUpButton *iconStyle = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(112, 112, 288, 26) pullsDown:NO];
    [iconStyle addItemWithTitle:@"Classic white"];
    [iconStyle addItemWithTitle:@"Same style as in the Dock"];
    [iconStyle selectItemAtIndex:[defaults boolForKey:SNDockIconKey] ? 1 : 0];
    [view addSubview:iconStyle];

    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Study Notes";
    alert.informativeText = @"Notes in an iCloud account are uploaded to iCloud, with everything you write in them. "
                            @"To keep them on this Mac only, turn on the “On My Mac” account in the settings of Notes and choose it here.";
    alert.accessoryView = view;
    [alert addButtonWithTitle:@"OK"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    NSString *name = account.selectedItem.representedObject;
    if (name) [defaults setObject:name forKey:SNAccountKey];
    else [defaults removeObjectForKey:SNAccountKey];
    [defaults setBool:patient.state == NSControlStateValueOn forKey:SNPatientKey];
    [defaults setBool:onTop.state == NSControlStateValueOn forKey:SNOnTopKey];
    [defaults setBool:one.state == NSControlStateValueOn forKey:SNOneKey];
    [defaults setInteger:onDelete.indexOfSelectedItem forKey:SNOnDeleteKey];
    [defaults setBool:iconStyle.indexOfSelectedItem == 1 forKey:SNDockIconKey];
    [defaults setBool:YES forKey:SNSetUpKey];
    [self refreshIcons];
    void (^done)(void) = info[@"done"];
    if (done) done();
}

@end
