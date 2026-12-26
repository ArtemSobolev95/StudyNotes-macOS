// Text handling, without a viewer or Notes. macOS: clang -fobjc-arc -framework Foundation -ISources Sources/SNText.m Tests/test_text.m -o t && ./t
#import "SNText.h"
static int failed;
#define CHECK(x) do { if (!(x)) { failed++; printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)
int main(void) { @autoreleasepool {
    NSString *code = SNStudyCode(@"1.2.840.113619.2.1"), *title = nil;
    CHECK(code.length == 12 && [code isEqualToString:SNStudyCode(@"1.2.840.113619.2.1")]);
    CHECK(![code isEqualToString:SNStudyCode(@"1.2.840.113619.2.2")]);
    NSMutableSet *codes = [NSMutableSet set];
    for (int i = 0; i < 100000; i++) [codes addObject:SNStudyCode([NSString stringWithFormat:@"1.2.840.113619.2.%d", i])];
    CHECK(codes.count == 100000);

    NSString *t = SNTitle(nil, @"MR", @"Головной  мозг", @"26.12.2026 14:35", code);
    CHECK([t isEqualToString:[@"MR · Головной мозг · 26.12.2026 14:35 " stringByAppendingString:code]]);
    CHECK([SNTitle(@"", @"", nil, nil, code) isEqualToString:code]);
    NSString *plain = [t stringByAppendingString:@"\nочаг 5 мм\r\n\n  x\u00A0< 3\n\n"];
    CHECK([SNSplit(plain, code, &title) isEqualToString:@"очаг 5 мм\n\n  x < 3"] && [title isEqualToString:t]);
    CHECK([SNSplit(t, code, &title) isEqualToString:@""] && title);
    CHECK([SNSplit(@"Renamed\ntext", code, &title) isEqualToString:@"Renamed\ntext"] && title == nil);
    CHECK([SNSplit(nil, code, &title) isEqualToString:@""] && title == nil);

    CHECK([SNHTML(@"a & <b>  я 😀") isEqualToString:@"<div><h1>a &amp; &lt;b&gt; &#160;&#1103; &#128512;</h1></div><div><br></div>"]);
    CHECK([SNHTML(t) canBeConvertedToEncoding:NSASCIIStringEncoding]);
    NSSet *found = SNCodesIn(@[t, @"Intro", @"x [12345]", @"[0123456789] old"]);
    CHECK(found.count == 2 && [found containsObject:code] && [found containsObject:@"[0123456789]"]);
    printf(failed ? "%d failed\n" : "All text tests passed\n", failed);
    return failed != 0;
} }
