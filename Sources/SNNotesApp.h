//
//  SNNotesApp.h — finds, makes and shows notes in the Notes app, with AppleScript run by /usr/bin/osascript.
//  Every call waits for Notes: call from a background queue.
//

#import <Foundation/Foundation.h>

extern NSString *const SNErrorDomain;
/// AppleScript error numbers used as codes: macOS did not let the viewer control Notes.
enum { SNErrorNotAllowed = -1743, SNErrorNoAccount = 9001, SNErrorLaunch = 9002, SNErrorAnswer = 9003 };

/// Where a study's note is, or will be made.
@interface SNPlace : NSObject
@property (copy) NSString *noteID;    // nil when unknown
@property (copy) NSString *account;   // for a new note; nil: the default account of Notes
@property (copy) NSString *folder;
@property (copy) NSString *code;
@end

/// A note as Notes has it.
@interface SNFound : NSObject
@property (copy) NSString *noteID, *name, *folder;
@property (copy) NSString *plaintext;   // empty for a locked note
@end

@interface SNNotesApp : NSObject
/// The account names.
+ (NSArray<NSString *> *)accounts:(NSError **)error;
/// The identifiers and the names of the notes in this folder, in every account.
+ (BOOL)listFolder:(NSString *)folder ids:(NSArray **)ids names:(NSArray **)names error:(NSError **)error;
/// The note, or nil: with *error nil there is none (or it is in Recently Deleted).
+ (SNFound *)noteAt:(SNPlace *)place error:(NSError **)error;
/// Makes a new note there.
+ (SNFound *)makeHTML:(NSString *)html at:(SNPlace *)place error:(NSError **)error;
/// Moves the note to Recently Deleted. Not for one that is there already: that would remove it for good.
+ (BOOL)deleteNoteID:(NSString *)noteID error:(NSError **)error;
/// Brings Notes to the front with the note in a window of its own.
+ (BOOL)showNoteID:(NSString *)noteID error:(NSError **)error;
@end
