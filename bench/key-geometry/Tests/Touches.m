#import "Touches.h"
#import <objc/runtime.h>
@interface XCPointerEventPath : NSObject
- (instancetype)initForTouchAtPoint:(CGPoint)point offset:(NSTimeInterval)offset;
- (void)moveToPoint:(CGPoint)point atOffset:(NSTimeInterval)offset;
- (void)liftUpAtOffset:(NSTimeInterval)offset;
@end
@interface XCSynthesizedEventRecord : NSObject
- (instancetype)initWithName:(NSString *)name;
- (instancetype)initWithName:(NSString *)name interfaceOrientation:(NSInteger)orientation;
- (void)addPointerEventPath:(XCPointerEventPath *)path;
- (BOOL)synthesizeWithError:(NSError **)error;
- (instancetype)initWithName:(NSString *)name displayID:(long long)display;
@end
@implementation Touches
+ (BOOL)play:(NSArray<NSValue *> *)points at:(NSArray<NSNumber *> *)times held:(NSTimeInterval)held orientation:(NSInteger)orientation error:(NSError **)error {
    // The iPhone Duo's inner screen is a display of its own.
    NSString *display = NSProcessInfo.processInfo.environment[@"BENCH_DISPLAY"];
    XCSynthesizedEventRecord *record = display ? [(id)[NSClassFromString(@"XCSynthesizedEventRecord") alloc] initWithName:@"Key bench" displayID:display.longLongValue]
        : orientation == UIInterfaceOrientationPortrait
        ? [(id)[NSClassFromString(@"XCSynthesizedEventRecord") alloc] initWithName:@"Key bench"]
        : [(id)[NSClassFromString(@"XCSynthesizedEventRecord") alloc] initWithName:@"Key bench" interfaceOrientation:orientation];
    [points enumerateObjectsUsingBlock:^(NSValue *value, NSUInteger i, BOOL *stop) {
        XCPointerEventPath *path = [[NSClassFromString(@"XCPointerEventPath") alloc] initForTouchAtPoint:value.CGPointValue offset:times[i].doubleValue];
        [path liftUpAtOffset:times[i].doubleValue + held];
        [record addPointerEventPath:path];
    }];
    return [record synthesizeWithError:error];
}
+ (BOOL)trace:(NSArray<NSValue *> *)points at:(NSArray<NSNumber *> *)times up:(NSTimeInterval)up error:(NSError **)error {
    XCSynthesizedEventRecord *record = [(id)[NSClassFromString(@"XCSynthesizedEventRecord") alloc] initWithName:@"Key bench"];
    XCPointerEventPath *path = [[NSClassFromString(@"XCPointerEventPath") alloc] initForTouchAtPoint:points[0].CGPointValue offset:times[0].doubleValue];
    for (NSUInteger i = 1; i < points.count; i++) [path moveToPoint:points[i].CGPointValue atOffset:times[i].doubleValue];
    [path liftUpAtOffset:up];
    [record addPointerEventPath:path];
    return [record synthesizeWithError:error];
}
+ (NSArray<NSString *> *)selectors {
    NSMutableArray *names = [NSMutableArray new];
    for (NSString *name in @[@"XCSynthesizedEventRecord", @"XCPointerEventPath"]) {
        unsigned count = 0; Method *list = class_copyMethodList(NSClassFromString(name), &count);
        for (unsigned i = 0; i < count; i++) [names addObject:[NSString stringWithFormat:@"%@ %@", name, NSStringFromSelector(method_getName(list[i]))]];
        free(list);
    }
    return names;
}
@end
