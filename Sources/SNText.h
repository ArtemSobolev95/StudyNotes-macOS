//
//  SNText.h — the text side of a study note: titles, HTML for Notes, and what may be edited safely.
//  Foundation only, so that it can be tested without a viewer (Tests/test_text.m).
//

#import <Foundation/Foundation.h>

/// A short code from the Study Instance UID, e.g. "[3F09A1C27B]". It ends every title, and finds the
/// note again when its identifier is unknown (another Mac, a lost link).
NSString *SNStudyCode(NSString *studyUID);

/// "MR · Brain · 26.12.2026 14:35 [3F09A1C27B]", with "Name, ID · " in front when patient is given.
NSString *SNTitle(NSString *patient, NSString *modality, NSString *description, NSString *date, NSString *code);

/// Line ends to \n, no-break spaces to spaces, no white space at the end.
NSString *SNNormalized(NSString *text);

/// Splits the plain text of a note in its title line and the rest. *title is nil, and the whole text is
/// returned, when the first line is not a title made by the plugin (it was changed in Notes).
NSString *SNSplit(NSString *plaintext, NSString *code, NSString **title);

/// A new note as HTML for Notes, in ASCII only: its title and an empty line to write in.
NSString *SNHTML(NSString *title);

/// The codes (see SNStudyCode) found in the names of notes.
NSSet<NSString *> *SNCodesIn(NSArray<NSString *> *names);
