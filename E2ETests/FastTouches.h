#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// One finger: where it goes down, when, and when it lifts, in seconds from the start.
@interface FastTouch : NSObject
@property (nonatomic) CGPoint point;
@property (nonatomic) NSTimeInterval down;
@property (nonatomic) NSTimeInterval up;
/// Where it slides before it lifts, if anywhere, and when it starts. It takes 0.4 seconds unless told
/// otherwise: faster is a swipe, which the system keyboard may take for a word.
@property (nonatomic) CGPoint end;
@property (nonatomic) NSTimeInterval slides;
@property (nonatomic) NSTimeInterval takes;
- (instancetype)initWithPoint:(CGPoint)point down:(NSTimeInterval)down up:(NSTimeInterval)up;
@end

/// Plays touches that overlap, as two thumbs make them. XCUITest's public taps wait for the app to be
/// idle between them, so they can neither overlap nor be fast. Test code only.
@interface FastTouches : NSObject
+ (BOOL)play:(NSArray<FastTouch *> *)touches error:(NSError **)error;
/// On another screen than the main one: the iPhone Duo's inner screen is a display of its own. 0 is the main screen.
+ (BOOL)play:(NSArray<FastTouch *> *)touches onDisplay:(long long)display error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
