#import "FastTouches.h"

// XCUITest's own event classes, which are not in its public headers.
@interface XCPointerEventPath : NSObject
- (instancetype)initForTouchAtPoint:(CGPoint)point offset:(double)offset;
- (void)liftUpAtOffset:(double)offset;
@end

@interface XCSynthesizedEventRecord : NSObject
- (instancetype)initWithName:(NSString *)name;
- (void)addPointerEventPath:(XCPointerEventPath *)path;
- (BOOL)synthesizeWithError:(NSError **)error;
@end

@implementation FastTouch
- (instancetype)initWithPoint:(CGPoint)point down:(NSTimeInterval)down up:(NSTimeInterval)up {
    if ((self = [super init])) { _point = point; _down = down; _up = up; }
    return self;
}
@end

@implementation FastTouches
+ (BOOL)play:(NSArray<FastTouch *> *)touches error:(NSError **)error {
    XCSynthesizedEventRecord *record = [[NSClassFromString(@"XCSynthesizedEventRecord") alloc] initWithName:@"Fast typing"];
    for (FastTouch *touch in touches) {
        XCPointerEventPath *path = [[NSClassFromString(@"XCPointerEventPath") alloc] initForTouchAtPoint:touch.point offset:touch.down];
        [path liftUpAtOffset:touch.up];
        [record addPointerEventPath:path];
    }
    return [record synthesizeWithError:error];
}
@end
