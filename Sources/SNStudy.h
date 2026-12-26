//
//  SNStudy.h — what the plugin needs of the viewer: the study in front, and its Report command.
//

#import <Cocoa/Cocoa.h>

@class ViewerController;

@interface SNStudy : NSObject
@property (copy) NSString *uid, *patientName, *patientID, *modality, *studyDescription, *dateText;

+ (SNStudy *)studyOfViewer:(ViewerController *)viewer;
+ (SNStudy *)studyOfFrontViewer;
/// From a study, series or image of the database.
+ (SNStudy *)studyOfObject:(id)object;
/// The study selected in the Database window, or that of the selected series.
+ (SNStudy *)selectedStudy;

@property (readonly) NSString *code;
/// Opens (or creates) the study's report with the viewer's own Report command. NO when neither the front
/// viewer nor the Database window shows this study.
- (BOOL)openReport;
@end
