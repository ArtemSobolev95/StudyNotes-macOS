//
//  SNDeletion.h — tells when the person deletes studies in the viewer.
//

#import <Foundation/Foundation.h>

@interface SNDeletion : NSObject
/// deleted: called on the main thread a moment after the database has saved the deletion, with the Study
/// Instance UIDs that no local database holds any more. Never for an automatic cleanup, a merge of studies
/// or a rebuild of the database.
+ (SNDeletion *)watch:(void (^)(NSArray<NSString *> *studyUIDs))deleted;
@end
