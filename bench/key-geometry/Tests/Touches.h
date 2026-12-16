#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Taps at exact places and times, played as one event. `orientation` is the one the points are in.
@interface Touches : NSObject
+ (BOOL)play:(NSArray<NSValue *> *)points at:(NSArray<NSNumber *> *)times held:(NSTimeInterval)held orientation:(NSInteger)orientation error:(NSError **)error;
/// One finger along a path.
+ (BOOL)trace:(NSArray<NSValue *> *)points at:(NSArray<NSNumber *> *)times up:(NSTimeInterval)up error:(NSError **)error;
+ (NSArray<NSString *> *)selectors;
@end
NS_ASSUME_NONNULL_END
