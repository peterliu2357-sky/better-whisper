#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Swift cannot catch an Objective-C exception: one raised under Swift code ends the app.
/// AVAudioEngine raises them for conditions that pass by themselves, so those calls go through here.
@interface BWExceptionCatcher : NSObject
/// Runs the block. An exception raised in it comes back as an error whose description is the exception's reason.
+ (BOOL)perform:(NS_NOESCAPE void (^)(void))block error:(NSError * _Nullable * _Nullable)error;
@end

NS_ASSUME_NONNULL_END
