//
//  SNStudy.m
//

#import "SNStudy.h"
#import "SNText.h"
#import <CoreData/CoreData.h>
#import <OsiriXAPI/ViewerController.h>
#import <OsiriXAPI/BrowserController.h>

@implementation SNStudy

static NSString *SNString(id object, NSString *key)
{
    id value = [object valueForKey:key];
    return [value isKindOfClass:NSString.class] ? value : @"";
}

+ (SNStudy *)studyOfObject:(id)object
{
    if (![object isKindOfClass:NSManagedObject.class]) return nil;
    NSString *entity = [[(NSManagedObject *)object entity] name];
    if ([entity isEqualToString:@"Image"]) { object = [object valueForKey:@"series"]; entity = @"Series"; }
    if ([entity isEqualToString:@"Series"]) { object = [object valueForKey:@"study"]; entity = @"Study"; }
    if (object == nil || ![entity isEqualToString:@"Study"]) return nil;

    SNStudy *study = [[SNStudy alloc] init];
    study.uid = SNString(object, @"studyInstanceUID");
    if (study.uid.length == 0) return nil;
    study.patientName = SNString(object, @"name");
    study.patientID = SNString(object, @"patientID");
    study.modality = SNString(object, @"modality");
    study.studyDescription = SNString(object, @"studyName");
    NSDate *date = [object valueForKey:@"date"];
    if ([date isKindOfClass:NSDate.class]) {
        NSDateFormatter *format = [[NSDateFormatter alloc] init];
        format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        format.dateFormat = @"dd.MM.yyyy HH:mm";
        study.dateText = [format stringFromDate:date];
    }
    return study;
}

+ (SNStudy *)studyOfViewer:(ViewerController *)viewer
{
    return viewer ? [self studyOfObject:[viewer currentStudy]] : nil;
}

+ (SNStudy *)studyOfFrontViewer
{
    return [self studyOfViewer:[ViewerController frontMostDisplayed2DViewer]];
}

+ (SNStudy *)selectedStudy
{
    return [self studyOfObject:[[[BrowserController currentBrowser] databaseSelection] firstObject]];
}

- (NSString *)code
{
    return SNStudyCode(self.uid);
}

- (BOOL)openReport
{
    if ([[SNStudy studyOfFrontViewer].uid isEqualToString:self.uid]) {
        // The browser and the viewers have the same command; sent by name, so that both headers do.
        return [NSApp sendAction:@selector(generateReport:) to:[ViewerController frontMostDisplayed2DViewer] from:nil];
    }
    if ([[SNStudy selectedStudy].uid isEqualToString:self.uid]) {
        return [NSApp sendAction:@selector(generateReport:) to:[BrowserController currentBrowser] from:nil];
    }
    return NO;
}

@end
