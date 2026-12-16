#import "FastTouches.h"

// XCUITest's own event classes, which are not in its public headers.
@interface XCPointerEventPath : NSObject
- (instancetype)initForTouchAtPoint:(CGPoint)point offset:(double)offset;
- (void)moveToPoint:(CGPoint)point atOffset:(double)offset;
- (void)liftUpAtOffset:(double)offset;
@end

@interface XCSynthesizedEventRecord : NSObject
- (instancetype)initWithName:(NSString *)name;
- (instancetype)initWithName:(NSString *)name displayID:(long long)display;
- (void)addPointerEventPath:(XCPointerEventPath *)path;
- (BOOL)synthesizeWithError:(NSError **)error;
@end

@implementation FastTouch
- (instancetype)initWithPoint:(CGPoint)point down:(NSTimeInterval)down up:(NSTimeInterval)up {
    if ((self = [super init])) { _point = point; _down = down; _up = up; _takes = 0.4; }
    return self;
}
@end

@implementation FastTouches
+ (BOOL)play:(NSArray<FastTouch *> *)touches error:(NSError **)error {
    return [self play:touches onDisplay:0 error:error];
}

+ (BOOL)play:(NSArray<FastTouch *> *)touches onDisplay:(long long)display error:(NSError **)error {
    XCSynthesizedEventRecord *record = [NSClassFromString(@"XCSynthesizedEventRecord") alloc];
    record = display ? [record initWithName:@"Fast typing" displayID:display] : [record initWithName:@"Fast typing"];
    for (FastTouch *touch in touches) {
        XCPointerEventPath *path = [[NSClassFromString(@"XCPointerEventPath") alloc] initForTouchAtPoint:touch.point offset:touch.down];
        // Between two points the finger moves evenly, so without this it would leave the key while it is to hold still.
        if (touch.slides > 0) [path moveToPoint:touch.point atOffset:touch.slides];
        for (int step = 1; touch.slides > 0 && step <= 10; step++) {
            CGPoint to = CGPointMake(touch.point.x + (touch.end.x - touch.point.x) * step / 10, touch.point.y + (touch.end.y - touch.point.y) * step / 10);
            [path moveToPoint:to atOffset:touch.slides + touch.takes / 10 * step];
        }
        [path liftUpAtOffset:touch.up];
        [record addPointerEventPath:path];
    }
    return [record synthesizeWithError:error];
}
@end
