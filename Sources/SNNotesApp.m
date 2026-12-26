//
//  SNNotesApp.m
//

#import "SNNotesApp.h"

NSString *const SNErrorDomain = @"StudyNotes";

@implementation SNPlace
@end
@implementation SNFound
@end

static NSError *SNMakeError(NSInteger code, NSString *text)
{
    return [NSError errorWithDomain:SNErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: text ?: @""}];
}

@implementation SNNotesApp

+ (NSString *)run:(NSString *)action place:(SNPlace *)place file:(NSString *)path error:(NSError **)error
{
    NSString *script = [[NSBundle bundleForClass:SNNotesApp.class] pathForResource:@"notes" ofType:@"applescript"];
    if (script == nil) {
        if (error) *error = SNMakeError(SNErrorLaunch, @"The plugin is incomplete: notes.applescript is missing.");
        return nil;
    }
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/bin/osascript";
    task.arguments = @[script, action, place.noteID ?: @"", place.account ?: @"", place.folder ?: @"",
                       place.code ?: @"", path ?: @""];
    NSPipe *output = [NSPipe pipe], *errors = [NSPipe pipe];
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    task.standardOutput = output;
    task.standardError = errors;
    @try {
        [task launch];
    } @catch (NSException *exception) {
        if (error) *error = SNMakeError(SNErrorLaunch, exception.reason);
        return nil;
    }
    // Error text is a line or two, and fits in its pipe while the answer is read.
    NSData *answer = [output.fileHandleForReading readDataToEndOfFile];
    NSData *problem = [errors.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];

    if (task.terminationStatus != 0) {
        NSString *text = [[NSString alloc] initWithData:problem encoding:NSUTF8StringEncoding] ?: @"";
        NSInteger code = SNErrorAnswer;
        // "123:456: execution error: Not authorized to send Apple events to Notes. (-1743)"
        NSRange open = [text rangeOfString:@"(" options:NSBackwardsSearch];
        if (open.location != NSNotFound) {
            NSInteger number = [[text substringFromIndex:NSMaxRange(open)] integerValue];
            if (number != 0) code = number;
        }
        NSRange label = [text rangeOfString:@"execution error: "];
        if (label.location != NSNotFound) text = [text substringFromIndex:NSMaxRange(label)];
        text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (error) *error = SNMakeError(code, text);
        return nil;
    }
    NSString *text = [[NSString alloc] initWithData:answer encoding:NSUTF8StringEncoding];
    if (text == nil) {
        if (error) *error = SNMakeError(SNErrorAnswer, @"Notes gave an answer that cannot be read.");
        return nil;
    }
    if ([text hasSuffix:@"\n"]) text = [text substringToIndex:text.length - 1];
    return text;
}

+ (NSArray<NSString *> *)accounts:(NSError **)error
{
    NSString *answer = [self run:@"accounts" place:nil file:nil error:error];
    if (answer == nil) return nil;
    return answer.length ? [answer componentsSeparatedByString:@"\x1F"] : @[];
}

+ (BOOL)listFolder:(NSString *)folder ids:(NSArray **)ids names:(NSArray **)names error:(NSError **)error
{
    SNPlace *place = [[SNPlace alloc] init];
    place.folder = folder;
    NSString *answer = [self run:@"list" place:place file:nil error:error];
    NSArray *fields = [answer componentsSeparatedByString:@"\x1F"];
    if (fields.count != 3) {
        if (answer && error) *error = SNMakeError(SNErrorAnswer, @"Notes gave an unexpected answer.");
        return NO;
    }
    *ids = [fields[1] length] ? [fields[1] componentsSeparatedByString:@"\x1E"] : @[];
    *names = [fields[2] length] ? [fields[2] componentsSeparatedByString:@"\x1E"] : @[];
    return YES;
}

+ (SNFound *)parse:(NSString *)answer error:(NSError **)error
{
    NSArray *fields = [answer componentsSeparatedByString:@"\x1F"];
    if (fields.count < 5 || ![fields[0] isEqualToString:@"note"]) {
        if (error) *error = SNMakeError(SNErrorAnswer, @"Notes gave an unexpected answer.");
        return nil;
    }
    SNFound *note = [[SNFound alloc] init];
    note.noteID = fields[1];
    note.folder = fields[2];
    note.name = fields[3];
    note.plaintext = fields[4];
    return note;
}

+ (SNFound *)noteAt:(SNPlace *)place error:(NSError **)error
{
    NSString *answer = [self run:@"find" place:place file:nil error:error];
    if (answer == nil || [answer isEqualToString:@"none"]) return nil;
    SNFound *note = [self parse:answer error:error];
    // Notes still finds a deleted note by its identifier for 30 days.
    NSArray *deleted = @[@"Recently Deleted", @"Недавно удаленные", @"Недавно удалённые"];
    if (note && place.noteID.length && [deleted containsObject:note.folder]) {
        SNPlace *again = [[SNPlace alloc] init];
        again.folder = place.folder;
        again.code = place.code;
        return [self noteAt:again error:error];
    }
    return note;
}

+ (SNFound *)makeHTML:(NSString *)html at:(SNPlace *)place error:(NSError **)error
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"StudyNotes-%@.txt", NSUUID.UUID.UUIDString]];
    NSData *data = [html dataUsingEncoding:NSASCIIStringEncoding];
    if (data == nil || ![NSFileManager.defaultManager createFileAtPath:path contents:data
                                                             attributes:@{NSFilePosixPermissions: @0600}]) {
        if (error) *error = SNMakeError(SNErrorLaunch, @"A temporary file could not be written.");
        return nil;
    }
    NSString *answer = [self run:@"make" place:place file:path error:error];
    [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
    return answer ? [self parse:answer error:error] : nil;
}

+ (BOOL)deleteNoteID:(NSString *)noteID error:(NSError **)error
{
    SNPlace *place = [[SNPlace alloc] init];
    place.noteID = noteID;
    return noteID.length && [self run:@"delete" place:place file:nil error:error] != nil;
}

+ (BOOL)showNoteID:(NSString *)noteID error:(NSError **)error
{
    SNPlace *place = [[SNPlace alloc] init];
    place.noteID = noteID;
    return [self run:@"show" place:place file:nil error:error] != nil;
}

@end
