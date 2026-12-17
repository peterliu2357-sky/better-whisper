// Plays fingers into the simulator as its touch screen would: true timing, any number of fingers.
// XCTest's own player leaves out the pauses between touches. This one keeps them.
// hid <in.json> <out.json> <pause>; in: [{"w":466,"h":678,"touches":[{"pts":[[x,y,t],...],"up":t}]}], out: [{"begin","end","late","downs"}]
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <mach/mach_time.h>
typedef struct __IOHIDEvent *IOHIDEventRef; typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef uint32_t IOHIDEventField; typedef double IOHIDFloat;
static IOHIDEventSystemClientRef (*ClientCreate)(CFAllocatorRef);
static void (*Dispatch)(IOHIDEventSystemClientRef, IOHIDEventRef);
static IOHIDEventRef (*CreateDigitizer)(CFAllocatorRef, uint64_t, uint32_t type, uint32_t index, uint32_t identity, uint32_t mask, uint32_t button, IOHIDFloat x, IOHIDFloat y, IOHIDFloat z, IOHIDFloat tip, IOHIDFloat barrel, bool range, bool touch, uint32_t options);
static IOHIDEventRef (*CreateFinger)(CFAllocatorRef, uint64_t, uint32_t index, uint32_t identity, uint32_t mask, IOHIDFloat x, IOHIDFloat y, IOHIDFloat z, IOHIDFloat tip, IOHIDFloat twist, bool range, bool touch, uint32_t options);
static void (*Append)(IOHIDEventRef, IOHIDEventRef, uint32_t);
static void (*SetInt)(IOHIDEventRef, IOHIDEventField, CFIndex);
static void (*SetFloat)(IOHIDEventRef, IOHIDEventField, IOHIDFloat);
static void (*SetSender)(IOHIDEventRef, uint64_t);
static IOHIDEventSystemClientRef client;
#define FIELD(type, n) (((type) << 16) | (n))
enum { Digitizer = 11, Range = 1, Touch = 2, Position = 4 };
static double now(void) { return [NSProcessInfo processInfo].systemUptime; }
static void post(NSArray<NSDictionary *> *fingers) {   // each: i, x, y, down, change(mask), r
    uint64_t t = mach_absolute_time(); bool any = false; uint32_t mask = 0;
    for (NSDictionary *f in fingers) { if ([f[@"down"] boolValue]) any = true; mask |= [f[@"mask"] unsignedIntValue]; }
    IOHIDEventRef hand = CreateDigitizer(NULL, t, 3 /* hand */, 0, 0, mask, 0, 0, 0, 0, 0, 0, any, any, 0);
    SetInt(hand, FIELD(Digitizer, 25) /* is display integrated */, 1);
    for (NSDictionary *f in fingers) { bool d = [f[@"down"] boolValue];
        IOHIDEventRef e = CreateFinger(NULL, t, [f[@"i"] unsignedIntValue] + 1, [f[@"i"] unsignedIntValue] + 2, [f[@"mask"] unsignedIntValue], [f[@"x"] doubleValue], [f[@"y"] doubleValue], 0, d ? 0.3 : 0, 90, d, d, 0);
        SetFloat(e, FIELD(Digitizer, 20), [f[@"r"] doubleValue]); SetFloat(e, FIELD(Digitizer, 21), [f[@"r"] doubleValue]);
        Append(hand, e, 0); CFRelease(e); }
    SetSender(hand, 0x8000000817319372ULL);
    Dispatch(client, hand); CFRelease(hand);
}
static void at(double when) { double d = when - now(); if (d > 0.002) usleep((useconds_t)((d - 0.001) * 1e6)); while (now() < when) {} }
static NSDictionary *play(NSDictionary *c) {
    double w = [c[@"w"] doubleValue], h = [c[@"h"] doubleValue], step = 1.0 / 120; NSArray *touches = c[@"touches"];
    // All moments at which something happens: downs, ups and, while a finger moves, every 120th of a second.
    NSMutableArray *moments = [NSMutableArray new];
    [touches enumerateObjectsUsingBlock:^(NSDictionary *k, NSUInteger i, BOOL *stop) {
        NSArray *pts = k[@"pts"]; double a = [pts[0][2] doubleValue], up = [k[@"up"] doubleValue];
        [moments addObject:@[@(a), @0, @(i)]]; [moments addObject:@[@(up), @2, @(i)]];
        if (pts.count > 1) for (double t = a + step; t < up - 0.001; t += step) [moments addObject:@[@(t), @1, @(i)]];
    }];
    [moments sortUsingComparator:^(NSArray *a, NSArray *b) { NSComparisonResult r = [a[0] compare:b[0]]; return r ? r : [b[1] compare:a[1]]; }];
    NSMutableDictionary<NSNumber *, NSNumber *> *slot = [NSMutableDictionary new]; NSMutableIndexSet *used = [NSMutableIndexSet new];
    CGPoint (^where)(NSDictionary *, double) = ^(NSDictionary *k, double t) { NSArray *p = k[@"pts"]; NSUInteger n = p.count;
        if (t <= [p[0][2] doubleValue]) return CGPointMake([p[0][0] doubleValue], [p[0][1] doubleValue]);
        for (NSUInteger i = 1; i < n; i++) { double t0 = [p[i-1][2] doubleValue], t1 = [p[i][2] doubleValue]; if (t <= t1) { double f = t1 > t0 ? (t - t0) / (t1 - t0) : 1; return CGPointMake([p[i-1][0] doubleValue] + f * ([p[i][0] doubleValue] - [p[i-1][0] doubleValue]), [p[i-1][1] doubleValue] + f * ([p[i][1] doubleValue] - [p[i-1][1] doubleValue])); } }
        return CGPointMake([p[n-1][0] doubleValue], [p[n-1][1] doubleValue]); };
    double begin = now() + 0.03; double worst = 0; NSMutableArray *downs = [NSMutableArray new];
    for (NSArray *m in moments) { double t = [m[0] doubleValue]; int kind = [m[1] intValue]; NSNumber *i = m[2]; at(begin + t); worst = MAX(worst, now() - begin - t);
        if (kind == 0) { NSUInteger s = 0; while ([used containsIndex:s]) s++; [used addIndex:s]; slot[i] = @(s); [downs addObject:@(now())]; }
        NSMutableArray *f = [NSMutableArray new];
        for (NSNumber *j in [slot.allKeys sortedArrayUsingSelector:@selector(compare:)]) { NSDictionary *k = touches[j.unsignedIntegerValue]; CGPoint p = where(k, t); bool mine = [j isEqual:i];
            uint32_t mask = mine ? (kind == 1 ? Position : (Range | Touch | (kind == 0 ? 0 : 0))) : 0;
            [f addObject:@{@"i": slot[j], @"x": @(p.x / w), @"y": @(p.y / h), @"down": @(!(mine && kind == 2)), @"mask": @(mask), @"r": k[@"r"] ?: @5}]; }
        post(f);
        if (kind == 2) { [used removeIndex:slot[i].unsignedIntegerValue]; [slot removeObjectForKey:i]; } }
    return @{@"begin": @(begin), @"end": @(now()), @"late": @(worst), @"downs": downs, @"error": @""};
}
int main(int argc, char **argv) { @autoreleasepool {
    void *io = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW); if (!io) { printf("no IOKit %s\n", dlerror()); return 1; }
    ClientCreate = dlsym(io, "IOHIDEventSystemClientCreate"); Dispatch = dlsym(io, "IOHIDEventSystemClientDispatchEvent"); CreateDigitizer = dlsym(io, "IOHIDEventCreateDigitizerEvent"); CreateFinger = dlsym(io, "IOHIDEventCreateDigitizerFingerEvent");
    Append = dlsym(io, "IOHIDEventAppendEvent"); SetInt = dlsym(io, "IOHIDEventSetIntegerValue"); SetFloat = dlsym(io, "IOHIDEventSetFloatValue"); SetSender = dlsym(io, "IOHIDEventSetSenderID");
    client = ClientCreate(NULL); if (!client) return 2;
    // Each sentence of the file after a pause, and when each began; the clock is the simulator's and the Mac's.
    NSArray *batches = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])] options:0 error:nil]; NSMutableArray *out = [NSMutableArray new];
    for (NSDictionary *c in batches) { @autoreleasepool { [out addObject:play(c)]; usleep((useconds_t)(atof(argv[3]) * 1e6)); } }
    [[NSJSONSerialization dataWithJSONObject:out options:0 error:nil] writeToFile:@(argv[2]) atomically:YES];
    return 0;
} }
