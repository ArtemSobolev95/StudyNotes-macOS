//
//  SNText.m
//

#import "SNText.h"

NSString *SNStudyCode(NSString *studyUID)
{
    // FNV-1a, 64 bit; 40 bits are shown.
    uint64_t hash = 14695981039346656037ULL;
    for (const unsigned char *c = (const unsigned char *)studyUID.UTF8String; c && *c; c++) {
        hash ^= *c;
        hash *= 1099511628211ULL;
    }
    hash ^= hash >> 40;
    return [NSString stringWithFormat:@"[%010llX]", (unsigned long long)(hash & 0xFFFFFFFFFFULL)];
}

static NSString *SNOneLine(NSString *string)
{
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [string componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
        if (word.length) [words addObject:word];
    }
    NSString *line = [words componentsJoinedByString:@" "];
    if (line.length > 40) {
        NSRange whole = [line rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 40)];
        line = [[line substringWithRange:whole] stringByAppendingString:@"…"];
    }
    return line;
}

NSString *SNTitle(NSString *patient, NSString *modality, NSString *description, NSString *date, NSString *code)
{
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *part in @[patient ?: @"", modality ?: @"", description ?: @"", date ?: @""]) {
        NSString *line = SNOneLine(part);
        if (line.length) [parts addObject:line];
    }
    [parts addObject:code];
    NSString *joined = [parts componentsJoinedByString:@" · "];
    return [joined stringByReplacingOccurrencesOfString:[@" · " stringByAppendingString:code]
                                             withString:[@" " stringByAppendingString:code]];
}

NSString *SNNormalized(NSString *text)
{
    NSMutableString *s = [NSMutableString stringWithString:text ?: @""];
    NSArray *pairs = @[@[@"\r\n", @"\n"], @[@"\r", @"\n"], @[@"\u2028", @"\n"], @[@"\u2029", @"\n"], @[@"\u00A0", @" "]];
    for (NSArray *pair in pairs) {
        [s replaceOccurrencesOfString:pair.firstObject withString:pair.lastObject options:NSLiteralSearch range:NSMakeRange(0, s.length)];
    }
    NSUInteger end = s.length;
    NSCharacterSet *white = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    while (end > 0 && [white characterIsMember:[s characterAtIndex:end - 1]]) end--;
    return [s substringToIndex:end];
}

NSString *SNSplit(NSString *plaintext, NSString *code, NSString **title)
{
    NSString *all = SNNormalized(plaintext);
    NSRange lineEnd = [all rangeOfString:@"\n"];
    NSString *first = lineEnd.location == NSNotFound ? all : [all substringToIndex:lineEnd.location];
    if (code.length && [first rangeOfString:code].location != NSNotFound) {
        if (title) *title = first;
        return lineEnd.location == NSNotFound ? @"" : [all substringFromIndex:NSMaxRange(lineEnd)];
    }
    if (title) *title = nil;
    return all;
}

static NSString *SNEscapedLine(NSString *line)
{
    NSMutableString *out = [NSMutableString string];
    NSData *data = [line dataUsingEncoding:NSUTF32LittleEndianStringEncoding allowLossyConversion:YES];
    const unsigned char *bytes = data.bytes;
    BOOL afterSpace = YES;   // a space at the start of a line would be lost in HTML
    for (NSUInteger i = 0; i + 3 < data.length; i += 4) {
        uint32_t c = bytes[i] | (uint32_t)bytes[i + 1] << 8 | (uint32_t)bytes[i + 2] << 16 | (uint32_t)bytes[i + 3] << 24;
        if (c == 0xFEFF && i == 0) continue;
        if (c == '\t') { [out appendString:@"&#160;&#160;&#160;&#160;"]; afterSpace = YES; continue; }
        if (c == ' ') { [out appendString:afterSpace ? @"&#160;" : @" "]; afterSpace = !afterSpace; continue; }
        afterSpace = NO;
        if (c < 32) continue;
        if (c == '&') [out appendString:@"&amp;"];
        else if (c == '<') [out appendString:@"&lt;"];
        else if (c == '>') [out appendString:@"&gt;"];
        else if (c < 127) [out appendFormat:@"%c", (char)c];
        else [out appendFormat:@"&#%u;", c];
    }
    return out;
}

NSString *SNHTML(NSString *title)
{
    return [NSString stringWithFormat:@"<div><h1>%@</h1></div><div><br></div>", SNEscapedLine(title)];
}

NSSet<NSString *> *SNCodesIn(NSArray<NSString *> *names)
{
    NSRegularExpression *code = [NSRegularExpression regularExpressionWithPattern:@"\\[[0-9A-F]{10}\\]" options:0 error:NULL];
    NSMutableSet *codes = [NSMutableSet set];
    for (NSString *name in names) {
        for (NSTextCheckingResult *match in [code matchesInString:name options:0 range:NSMakeRange(0, name.length)]) {
            [codes addObject:[name substringWithRange:match.range]];
        }
    }
    return codes;
}
